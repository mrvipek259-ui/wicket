// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ERC4626} from "@openzeppelin/contracts/token/ERC20/extensions/ERC4626.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IStakedAvax} from "./interfaces/IStakedAvax.sol";
import {IWAVAX} from "./interfaces/IWAVAX.sol";

/// @title ExitVault (Wicket)
/// @notice Instant exit from BENQI sAVAX. A seller sells sAVAX to the vault at BENQI's own exchange rate minus a fee
///         and receives native AVAX in the same transaction. The vault puts the sAVAX into BENQI's unstaking queue
///         (`requestUnlock`) and later collects the AVAX (`collect`, which anyone may call). Depositors provide the
///         AVAX as WAVAX through ERC-4626 and earn the fees.
/// @dev Accounting. totalAssets = liquid (WAVAX + native AVAX held) + queued (the sum of `avaxAmount` over the vault's
///      open BENQI requests, read live from BENQI). BENQI fixes a request's AVAX amount when it is opened and there is
///      no slashing on Avalanche, so the vault's only risk is time: how long BENQI takes to mature and fund a request.
///      - A sale moves `payout` out of liquid and adds `avaxValue` to queued: totalAssets rises by exactly `fee` at
///        sale time, by design. Whoever holds shares at that moment shares the fee, including a depositor who joined
///        just before the sale; withdrawals are capped by liquid assets, so such a depositor may have to wait.
///      - `collect` moves AVAX from queued to liquid and leaves totalAssets unchanged.
///      - Withdrawals are capped by liquid assets (`maxWithdraw`, `maxRedeem`): queued AVAX is paid out only after
///        it is collected.
///      - Liquidity reserve: a sale may not leave more than `maxUtilizationBps` of totalAssets queued, so right after
///        every sale the rest (20% with 8000) is liquid for withdrawals. `maxSaleAvaxValue` gives the UI's maximum.
///      Fee. fee = avaxValue * (feeAprBps * cooldownPeriod / 365 days + utilPremiumBps * utilizationBps / 1e4) / 1e4,
///      with BENQI's current `cooldownPeriod()` and the pre-sale utilization (so the rate does not depend on the size
///      of the sale), rounded up once and capped at avaxValue; payout = avaxValue - fee.
///      BENQI pays a request by moving the user's last request into its slot, so request indexes are not stable: the
///      vault never stores an index and never calls `redeem(uint256)`; it only calls the argument-less `redeem()`.
///      No owner, no admin, no setters, no upgrade: every parameter is an immutable set in the constructor.
///      The gas of totalAssets and collect grows with the number of open requests, hence `maxOpenRequests`. Anyone
///      can fill those slots with minimum-size sales (paying the fee) until they mature and are collected; sales then
///      wait. sAVAX sent to the vault directly is not counted and cannot be recovered.
contract ExitVault is ERC4626, ReentrancyGuard {
    using SafeERC20 for IERC20;

    uint256 private constant BPS = 10_000;
    uint256 private constant YEAR = 365 days;

    /// @notice Wrapped AVAX, the vault's ERC-4626 asset.
    IWAVAX public immutable wavax;
    /// @notice BENQI sAVAX (on Fuji: the declared MockStakedAvax).
    IStakedAvax public immutable stakedAvax;
    /// @notice Annual time-value fee charged for the cooldown period, in basis points (1200 = 12% a year).
    uint256 public immutable feeAprBps;
    /// @notice Extra fee at 100% utilization, in basis points, linear in utilization (20 = 0.20%).
    uint256 public immutable utilPremiumBps;
    /// @notice Largest payout of one sale as a share of liquid assets, in basis points (5000 = 50%).
    uint256 public immutable maxSaleBps;
    /// @notice Largest share of totalAssets that may be queued in BENQI right after a sale, in basis points
    ///         (8000 = 80%). Sales stop when the vault would be more than 80% queued, so at least 20% of totalAssets
    ///         stays liquid for withdrawals at sale time. Withdrawals may then use that reserve; deposits and
    ///         `collect` refill it.
    uint256 public immutable maxUtilizationBps;
    /// @notice Most BENQI unlock requests the vault keeps open at once.
    uint256 public immutable maxOpenRequests;
    /// @notice Smallest sale, in AVAX value (wei).
    uint256 public immutable minSaleAvax;

    event Sold(address indexed seller, uint256 shares, uint256 avaxValue, uint256 fee, uint256 payout);
    event Collected(address indexed caller, uint256 received);

    error ZeroAddress();
    error InvalidParameter();
    error ZeroShares();
    error SaleBelowMinimum(uint256 avaxValue, uint256 minSaleAvax);
    error TooManyOpenRequests(uint256 openRequests, uint256 maxOpenRequests);
    error InsufficientLiquidity(uint256 payout, uint256 liquid);
    error SaleTooLarge(uint256 payout, uint256 maxPayout);
    /// @param utilizationAfterBps Utilization the sale would leave, rounded up (so always above the cap).
    error UtilizationCapExceeded(uint256 utilizationAfterBps, uint256 maxUtilizationBps);
    error SlippageExceeded(uint256 payout, uint256 minAvaxOut);
    error UnexpectedUnlockAmount(uint256 expected, uint256 actual);
    error NativeTransferFailed();
    error UnexpectedSender(address sender);

    constructor(
        IWAVAX wavax_,
        IStakedAvax stakedAvax_,
        uint256 feeAprBps_,
        uint256 utilPremiumBps_,
        uint256 maxSaleBps_,
        uint256 maxUtilizationBps_,
        uint256 maxOpenRequests_,
        uint256 minSaleAvax_
    ) ERC20("Wicket Exit Vault", "wEXIT") ERC4626(IERC20(address(wavax_))) {
        if (address(wavax_) == address(0) || address(stakedAvax_) == address(0)) {
            revert ZeroAddress();
        }
        if (
            feeAprBps_ > BPS || utilPremiumBps_ > BPS || maxSaleBps_ == 0 || maxSaleBps_ > BPS
                || maxUtilizationBps_ == 0 || maxUtilizationBps_ > BPS || maxOpenRequests_ == 0
        ) {
            revert InvalidParameter();
        }
        wavax = wavax_;
        stakedAvax = stakedAvax_;
        feeAprBps = feeAprBps_;
        utilPremiumBps = utilPremiumBps_;
        maxSaleBps = maxSaleBps_;
        maxUtilizationBps = maxUtilizationBps_;
        maxOpenRequests = maxOpenRequests_;
        minSaleAvax = minSaleAvax_;
    }

    /// @notice Accepts native AVAX only from WAVAX (unwrapping) and from sAVAX (redemptions).
    /// @dev Compares immutables only, so it fits in the 2300 gas that WAVAX's `withdraw` forwards.
    receive() external payable {
        if (msg.sender != address(wavax) && msg.sender != address(stakedAvax)) revert UnexpectedSender(msg.sender);
    }

    // ------------------------------------------------------------------ selling

    /// @notice Sells `shares` sAVAX to the vault for native AVAX, paid to the caller in this transaction.
    /// @dev The caller must approve the vault for `shares` sAVAX first. The AVAX is sent last.
    /// @param shares sAVAX amount (BENQI shares) to sell.
    /// @param minAvaxOut Smallest acceptable payout; protects against a rate or utilization change before inclusion.
    /// @return payout Native AVAX sent to the caller.
    function sellSAvax(uint256 shares, uint256 minAvaxOut) external nonReentrant returns (uint256 payout) {
        if (shares == 0) revert ZeroShares();

        IStakedAvax.WithdrawalRequest[] memory requests = openRequests();
        uint256 liquid = liquidAssets();
        uint256 queued = _sumAvax(requests);
        uint256 avaxValue;
        uint256 fee;
        (avaxValue, fee, payout) = _quote(shares, liquid, queued);

        if (avaxValue < minSaleAvax) revert SaleBelowMinimum(avaxValue, minSaleAvax);
        uint256 open = requests.length;
        if (open >= maxOpenRequests) revert TooManyOpenRequests(open, maxOpenRequests);
        if (payout > liquid) revert InsufficientLiquidity(payout, liquid);
        uint256 maxPayout = liquid * maxSaleBps / BPS;
        if (payout > maxPayout) revert SaleTooLarge(payout, maxPayout);
        // After the sale, queued + avaxValue is queued out of totalAssets = liquid - payout + queued + avaxValue,
        // which is liquid + queued + fee.
        _revertIfOverUtilized(queued + avaxValue, liquid + queued + fee);
        if (payout < minAvaxOut) revert SlippageExceeded(payout, minAvaxOut);

        IERC20(address(stakedAvax)).safeTransferFrom(msg.sender, address(this), shares);
        stakedAvax.requestUnlock(shares);

        // BENQI appends the new request, so within this transaction it sits at index `open`. Check that BENQI fixed
        // exactly the AVAX value that was priced; the index is not stored anywhere.
        uint256 fixedAmount = stakedAvax.getWithdrawalRequests(address(this), open, open + 1)[0].avaxAmount;
        if (fixedAmount != avaxValue) revert UnexpectedUnlockAmount(avaxValue, fixedAmount);

        uint256 native = address(this).balance;
        if (native < payout) wavax.withdraw(payout - native);

        emit Sold(msg.sender, shares, avaxValue, fee, payout);

        (bool ok,) = msg.sender.call{value: payout}("");
        if (!ok) revert NativeTransferFailed();
    }

    /// @notice Collects every matured and funded BENQI request of the vault and wraps the AVAX. Anyone may call it;
    ///         the AVAX always goes to the vault.
    /// @return received AVAX paid by BENQI in this call; 0 (no revert) when nothing is matured and funded.
    function collect() external nonReentrant returns (uint256 received) {
        uint256 before = address(this).balance;
        stakedAvax.redeem();
        received = address(this).balance - before;
        _wrapNative();
        emit Collected(msg.sender, received);
    }

    // ------------------------------------------------------------------ views

    /// @notice Price of selling `shares` sAVAX now.
    /// @return avaxValue BENQI's AVAX value of the shares (`getPooledAvaxByShares`), fixed by `requestUnlock`.
    /// @return fee Time-value fee plus utilization premium, rounded up.
    /// @return payout avaxValue - fee, paid in native AVAX.
    function quoteSell(uint256 shares) external view returns (uint256 avaxValue, uint256 fee, uint256 payout) {
        return _quote(shares, liquidAssets(), queuedAssets());
    }

    /// @notice Largest BENQI AVAX value (`avaxValue`) one sale can have right now, for the UI's maximum. 0 means the
    ///         UI offers no sale now: every request slot is taken, or the room left is below `minSaleAvax`.
    /// @dev Conservative, so that a sale of this value always passes. Both bounds leave out the fee, and a fee only
    ///      relaxes them (payout = avaxValue - fee, and the fee stays in totalAssets); a slightly larger sale may
    ///      therefore still pass.
    ///      - avaxValue <= liquid * maxSaleBps / BPS, which is at most liquid: the payout passes
    ///        `InsufficientLiquidity` and `SaleTooLarge`.
    ///      - avaxValue <= maxUtilizationBps * (liquid + queued) / BPS - queued (0 if negative): the sale passes
    ///        `UtilizationCapExceeded`.
    ///      The UI converts the value to sAVAX shares with BENQI's `getSharesByPooledAvax`, which rounds down (and
    ///      reverts on 0, so check for 0 first). Those shares are worth at most this value, so the sale stays within
    ///      every cap; only a value within a wei or two of `minSaleAvax` can round below that minimum.
    function maxSaleAvaxValue() external view returns (uint256 avaxValue) {
        IStakedAvax.WithdrawalRequest[] memory requests = openRequests();
        if (requests.length >= maxOpenRequests) return 0;
        uint256 liquid = liquidAssets();
        uint256 queued = _sumAvax(requests);

        avaxValue = liquid * maxSaleBps / BPS;
        uint256 maxQueued = (liquid + queued) * maxUtilizationBps / BPS;
        uint256 utilizationRoom = maxQueued > queued ? maxQueued - queued : 0;
        if (utilizationRoom < avaxValue) avaxValue = utilizationRoom;
        if (avaxValue < minSaleAvax) return 0;
    }

    /// @notice WAVAX plus native AVAX held by the vault.
    function liquidAssets() public view returns (uint256) {
        return wavax.balanceOf(address(this)) + address(this).balance;
    }

    /// @notice AVAX owed to the vault by its open BENQI requests, read live from BENQI.
    function queuedAssets() public view returns (uint256) {
        return _sumAvax(openRequests());
    }

    /// @inheritdoc ERC4626
    function totalAssets() public view override returns (uint256) {
        return liquidAssets() + queuedAssets();
    }

    /// @notice Share of totalAssets waiting in BENQI's queue, in basis points.
    function utilizationBps() public view returns (uint256) {
        return _utilization(liquidAssets(), queuedAssets());
    }

    /// @notice The vault's open BENQI requests, straight from BENQI. Order changes when BENQI pays a request.
    function openRequests() public view returns (IStakedAvax.WithdrawalRequest[] memory) {
        uint256 count = stakedAvax.getUnlockRequestCount(address(this));
        if (count == 0) return new IStakedAvax.WithdrawalRequest[](0);
        return stakedAvax.getWithdrawalRequests(address(this), 0, count);
    }

    /// @notice Capped by liquid assets: queued AVAX is withdrawable only after `collect`.
    function maxWithdraw(address owner) public view override returns (uint256) {
        return Math.min(_convertToAssets(balanceOf(owner), Math.Rounding.Floor), liquidAssets());
    }

    /// @notice Capped by liquid assets: queued AVAX is withdrawable only after `collect`.
    function maxRedeem(address owner) public view override returns (uint256) {
        return Math.min(balanceOf(owner), _convertToShares(liquidAssets(), Math.Rounding.Floor));
    }

    // ------------------------------------------------------------------ ERC-4626 entry points (non-reentrant)

    function deposit(uint256 assets, address receiver) public override nonReentrant returns (uint256) {
        return super.deposit(assets, receiver);
    }

    function mint(uint256 shares, address receiver) public override nonReentrant returns (uint256) {
        return super.mint(shares, receiver);
    }

    function withdraw(uint256 assets, address receiver, address owner) public override nonReentrant returns (uint256) {
        return super.withdraw(assets, receiver, owner);
    }

    function redeem(uint256 shares, address receiver, address owner) public override nonReentrant returns (uint256) {
        return super.redeem(shares, receiver, owner);
    }

    // ------------------------------------------------------------------ internals

    /// @dev Six decimals of virtual shares (OpenZeppelin's inflation defence): a first depositor who donates assets
    ///      to inflate the share price must give up about a million times more than a victim could lose to
    ///      rounding, and the virtual shares keep part of every donation, so the attack does not pay. Vault shares
    ///      therefore have 18 + 6 = 24 decimals.
    function _decimalsOffset() internal pure override returns (uint8) {
        return 6;
    }

    /// @dev Native AVAX (from a redemption or a forced transfer) is wrapped before WAVAX is paid out.
    function _transferOut(address to, uint256 assets) internal override {
        _wrapNative();
        super._transferOut(to, assets);
    }

    function _wrapNative() private {
        uint256 native = address(this).balance;
        if (native != 0) wavax.deposit{value: native}();
    }

    function _quote(uint256 shares, uint256 liquid, uint256 queued)
        private
        view
        returns (uint256 avaxValue, uint256 fee, uint256 payout)
    {
        avaxValue = stakedAvax.getPooledAvaxByShares(shares);
        uint256 rateNumerator =
            feeAprBps * stakedAvax.cooldownPeriod() * BPS + utilPremiumBps * _utilization(liquid, queued) * YEAR;
        fee = Math.mulDiv(avaxValue, rateNumerator, BPS * BPS * YEAR, Math.Rounding.Ceil);
        if (fee > avaxValue) fee = avaxValue;
        payout = avaxValue - fee;
    }

    /// @dev Enforces queuedAfter / totalAfter <= maxUtilizationBps / BPS, without rounding.
    function _revertIfOverUtilized(uint256 queuedAfter, uint256 totalAfter) private view {
        if (queuedAfter * BPS > maxUtilizationBps * totalAfter) {
            revert UtilizationCapExceeded(Math.ceilDiv(queuedAfter * BPS, totalAfter), maxUtilizationBps);
        }
    }

    function _utilization(uint256 liquid, uint256 queued) private pure returns (uint256) {
        uint256 total = liquid + queued;
        return total == 0 ? 0 : queued * BPS / total;
    }

    function _sumAvax(IStakedAvax.WithdrawalRequest[] memory requests) private pure returns (uint256 sum) {
        for (uint256 i; i < requests.length; ++i) {
            sum += requests[i].avaxAmount;
        }
    }
}
