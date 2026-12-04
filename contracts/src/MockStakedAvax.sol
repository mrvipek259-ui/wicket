// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IStakedAvax} from "./interfaces/IStakedAvax.sol";

/// @title MockStakedAvax
/// @notice DECLARED MOCK of BENQI's StakedAvax (sAVAX) for Avalanche Fuji, where BENQI is not deployed.
///         Never deploy it on mainnet: there Wicket uses the real BENQI sAVAX, which the mainnet-fork test exercises.
/// @dev Implements exactly the IStakedAvax subset that Wicket uses, with the same require conditions, revert strings
///      and withdrawal funding formula as BENQI's StakedAvax (checked against the verified source of mainnet
///      implementation 0x97F85201c422Fb5A4f229279B95FeB5057666c82). Deliberate differences:
///      - No rewards, owner, admin roles, pause, minting cap or staking out. The AVAX received by `submit` stays in
///        this contract and pays the redemptions, so funding is real and the rate stays 1:1
///        (totalPooledAvax / totalShares; the first submit mints 1:1).
///      - Accelerated maturity: a request matures `cooldownPeriod() / SPEEDUP` seconds after it was opened
///        (172800 s / 960 = 180 s). `cooldownPeriod()` still returns BENQI's 172800, so the vault prices the fee for
///        the real 48 hours. Only the UI reads SPEEDUP; the vault never does.
///      - No legacy (pre-migration) requests, so only BENQI's cumulativeEnd funding branch exists.
///      - No receive(): a plain AVAX transfer reverts (BENQI's receive() stakes it through submit()).
contract MockStakedAvax is IStakedAvax, ReentrancyGuard {
    struct UnlockRequest {
        uint256 startedAt;
        uint256 shareAmount;
    }

    struct UnlockRequestAmounts {
        uint256 avaxAmount;
        uint256 cumulativeEnd;
    }

    /// @notice Maturity speed-up versus BENQI: 48 hours become 180 seconds.
    uint256 public constant SPEEDUP = 960;

    uint256 public totalPooledAvax;
    uint256 public totalShares;
    uint256 public totalWithdrawalAvaxRequested;
    uint256 public totalWithdrawalAvaxClaimed;

    mapping(address => uint256) internal shares;
    mapping(address => mapping(address => uint256)) internal allowances;
    mapping(address => UnlockRequest[]) internal userUnlockRequests;
    mapping(address => mapping(uint256 => UnlockRequestAmounts)) internal userUnlockRequestAmounts;

    event Submitted(address indexed user, uint256 avaxAmount, uint256 shareAmount);
    event UnlockRequested(address indexed user, uint256 shareAmount);
    event Redeem(address indexed user, uint256 unlockRequestedAt, uint256 shareAmount, uint256 avaxAmount);
    event WithdrawalRequested(
        address indexed user, uint256 startedAt, uint256 shareAmount, uint256 avaxAmount, uint256 cumulativeEnd
    );
    event WithdrawalRedeemed(address indexed user, uint256 indexed cumulativeEnd, uint256 avaxAmount);

    // ---------------------------------------------------------------- ERC-20 over shares

    function name() external pure returns (string memory) {
        return "Mock sAVAX (Wicket demo)";
    }

    function symbol() external pure returns (string memory) {
        return "mock-sAVAX";
    }

    function decimals() external pure returns (uint8) {
        return 18;
    }

    function totalSupply() external view returns (uint256) {
        return totalShares;
    }

    function balanceOf(address account) external view returns (uint256) {
        return shares[account];
    }

    function allowance(address owner, address spender) external view returns (uint256) {
        return allowances[owner][spender];
    }

    function transfer(address recipient, uint256 amount) external returns (bool) {
        _transfer(msg.sender, recipient, amount);
        return true;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        _approve(msg.sender, spender, amount);
        return true;
    }

    function transferFrom(address sender, address recipient, uint256 amount) external returns (bool) {
        uint256 currentAllowance = allowances[sender][msg.sender];
        require(currentAllowance >= amount, "TRANSFER_AMOUNT_EXCEEDS_ALLOWANCE");
        _transfer(sender, recipient, amount);
        _approve(sender, msg.sender, currentAllowance - amount);
        return true;
    }

    // ---------------------------------------------------------------- staking and unlocking

    /// @notice BENQI's cooldown today (48 h). Maturity in this mock is this value divided by SPEEDUP.
    function cooldownPeriod() public view virtual returns (uint256) {
        return 172800;
    }

    function submit() external payable nonReentrant returns (uint256) {
        uint256 deposit = msg.value;
        require(deposit != 0, "ZERO_DEPOSIT");

        uint256 shareAmount = getSharesByPooledAvax(deposit);
        if (shareAmount == 0) {
            shareAmount = deposit;
        }

        _mintShares(msg.sender, shareAmount);
        totalPooledAvax += deposit;

        emit Transfer(address(0), msg.sender, shareAmount);
        emit Submitted(msg.sender, deposit, shareAmount);
        return shareAmount;
    }

    function requestUnlock(uint256 shareAmount) external nonReentrant {
        require(shareAmount > 0, "Invalid unlock amount");
        require(shareAmount <= shares[msg.sender], "Unlock amount too large");

        uint256 avaxAmount = getPooledAvaxByShares(shareAmount);
        uint256 index = userUnlockRequests[msg.sender].length;
        userUnlockRequests[msg.sender].push(UnlockRequest(block.timestamp, shareAmount));
        _createWithdrawal(msg.sender, index, avaxAmount);

        emit UnlockRequested(msg.sender, shareAmount);
    }

    /// @notice Pays every matured and funded request of the caller; skips the others without reverting.
    function redeem() external nonReentrant {
        uint256 i;
        while (i < userUnlockRequests[msg.sender].length) {
            if (_isRedeemable(msg.sender, i)) {
                _redeem(i); // the last request moves into slot i, so i is checked again
            } else {
                ++i;
            }
        }
    }

    function redeem(uint256 unlockIndex) external nonReentrant {
        _redeem(unlockIndex);
    }

    // ---------------------------------------------------------------- views

    function getSharesByPooledAvax(uint256 avaxAmount) public view returns (uint256) {
        if (totalPooledAvax == 0) {
            return 0;
        }
        uint256 shareAmount = avaxAmount * totalShares / totalPooledAvax;
        require(shareAmount > 0, "Invalid share count");
        return shareAmount;
    }

    function getPooledAvaxByShares(uint256 shareAmount) public view returns (uint256) {
        if (totalShares == 0) {
            return 0;
        }
        return shareAmount * totalPooledAvax / totalShares;
    }

    function getUnlockRequestCount(address user) external view returns (uint256) {
        return userUnlockRequests[user].length;
    }

    function getWithdrawalRequests(address user, uint256 from, uint256 to)
        external
        view
        returns (WithdrawalRequest[] memory requests)
    {
        uint256 length = userUnlockRequests[user].length;
        if (to > length) {
            to = length;
        }
        require(from <= to, "Invalid withdrawal range");

        requests = new WithdrawalRequest[](to - from);
        for (uint256 i = from; i < to; ++i) {
            UnlockRequest storage request = userUnlockRequests[user][i];
            UnlockRequestAmounts storage amounts = userUnlockRequestAmounts[user][i];
            requests[i - from] =
                WithdrawalRequest(request.startedAt, request.shareAmount, amounts.avaxAmount, amounts.cumulativeEnd);
        }
    }

    function outstandingWithdrawalAvax() public view returns (uint256) {
        return totalWithdrawalAvaxRequested - totalWithdrawalAvaxClaimed;
    }

    function fundedWithdrawalAvax() public view returns (uint256) {
        uint256 outstanding = outstandingWithdrawalAvax();
        uint256 balance = address(this).balance;
        uint256 reserved = balance < outstanding ? balance : outstanding;
        return totalWithdrawalAvaxClaimed + reserved;
    }

    // ---------------------------------------------------------------- internals (same checks as BENQI)

    function _isMatured(uint256 startedAt) internal view returns (bool) {
        return startedAt + cooldownPeriod() / SPEEDUP <= block.timestamp;
    }

    function _isRedeemable(address user, uint256 index) internal view returns (bool) {
        UnlockRequestAmounts memory amounts = userUnlockRequestAmounts[user][index];
        return amounts.avaxAmount > 0 && _isMatured(userUnlockRequests[user][index].startedAt)
            && amounts.avaxAmount <= outstandingWithdrawalAvax() && amounts.cumulativeEnd <= fundedWithdrawalAvax();
    }

    function _redeem(uint256 index) internal {
        require(index < userUnlockRequests[msg.sender].length, "Invalid unlock request index");
        UnlockRequest memory request = userUnlockRequests[msg.sender][index];
        UnlockRequestAmounts memory amounts = userUnlockRequestAmounts[msg.sender][index];

        require(amounts.avaxAmount > 0, "NO_WITHDRAWAL_AVAX");
        require(_isMatured(request.startedAt), "Unlock request is not redeemable");
        require(amounts.avaxAmount <= outstandingWithdrawalAvax(), "WITHDRAWAL_EXCEEDS_OUTSTANDING");
        require(amounts.cumulativeEnd <= fundedWithdrawalAvax(), "WITHDRAWAL_NOT_FUNDED");

        _removeUnlockRequest(msg.sender, index);
        totalWithdrawalAvaxClaimed += amounts.avaxAmount;

        (bool success,) = msg.sender.call{value: amounts.avaxAmount}("");
        require(success, "AVAX transfer failed");

        emit Redeem(msg.sender, request.startedAt, request.shareAmount, amounts.avaxAmount);
        emit WithdrawalRedeemed(msg.sender, amounts.cumulativeEnd, amounts.avaxAmount);
    }

    function _createWithdrawal(address user, uint256 index, uint256 avaxAmount) internal {
        require(avaxAmount > 0, "ZERO_WITHDRAWAL_AVAX");
        UnlockRequest storage request = userUnlockRequests[user][index];

        _burnShares(user, request.shareAmount);
        totalPooledAvax -= avaxAmount;
        require(totalShares > 0 || totalPooledAvax == 0, "ZERO_SHARES_WITH_BACKING");

        totalWithdrawalAvaxRequested += avaxAmount;
        userUnlockRequestAmounts[user][index] = UnlockRequestAmounts(avaxAmount, totalWithdrawalAvaxRequested);

        emit Transfer(user, address(0), request.shareAmount);
        emit WithdrawalRequested(user, request.startedAt, request.shareAmount, avaxAmount, totalWithdrawalAvaxRequested);
    }

    /// @dev Swap-and-pop, as in BENQI: the last request moves into `index`.
    function _removeUnlockRequest(address user, uint256 index) internal {
        uint256 lastIndex = userUnlockRequests[user].length - 1;
        if (index != lastIndex) {
            userUnlockRequests[user][index] = userUnlockRequests[user][lastIndex];
            userUnlockRequestAmounts[user][index] = userUnlockRequestAmounts[user][lastIndex];
        }
        delete userUnlockRequestAmounts[user][lastIndex];
        userUnlockRequests[user].pop();
    }

    function _transfer(address sender, address recipient, uint256 amount) internal {
        require(sender != address(0), "TRANSFER_FROM_THE_ZERO_ADDRESS");
        require(recipient != address(0), "TRANSFER_TO_THE_ZERO_ADDRESS");
        require(sender != recipient, "TRANSFER_TO_SELF");
        uint256 currentSenderShares = shares[sender];
        require(amount <= currentSenderShares, "TRANSFER_AMOUNT_EXCEEDS_BALANCE");
        require(amount > 0, "TRANSFER_ZERO_VALUE");

        shares[sender] = currentSenderShares - amount;
        shares[recipient] += amount;
        emit Transfer(sender, recipient, amount);
    }

    function _approve(address owner, address spender, uint256 amount) internal {
        require(owner != address(0), "APPROVE_FROM_ZERO_ADDRESS");
        require(spender != address(0), "APPROVE_TO_ZERO_ADDRESS");
        allowances[owner][spender] = amount;
        emit Approval(owner, spender, amount);
    }

    function _mintShares(address recipient, uint256 shareAmount) internal {
        require(recipient != address(0), "MINT_TO_THE_ZERO_ADDRESS");
        require(shareAmount > 0, "MINT_ZERO_VALUE");
        totalShares += shareAmount;
        shares[recipient] += shareAmount;
    }

    function _burnShares(address account, uint256 shareAmount) internal {
        require(account != address(0), "BURN_FROM_THE_ZERO_ADDRESS");
        require(shareAmount > 0, "BURN_ZERO_VALUE");
        uint256 accountShares = shares[account];
        require(shareAmount <= accountShares, "BURN_AMOUNT_EXCEEDS_BALANCE");
        totalShares -= shareAmount;
        shares[account] = accountShares - shareAmount;
    }
}
