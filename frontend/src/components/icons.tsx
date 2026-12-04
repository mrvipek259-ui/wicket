import type { SVGProps } from "react";

type IconProps = SVGProps<SVGSVGElement>;

/** The Avalanche mark (large and small peak) on a 24 × 24 grid. */
const MARK = "M5.3 16.9 12 4.7l2.45 4.25-4.7 7.95Zm8.05 0 2.75-4.8 2.75 4.8Z";

export function AvaxIcon({ size = 24 }: { size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" aria-hidden>
      <circle cx="12" cy="12" r="12" className="fill-accent" />
      <path d={MARK} fill="white" stroke="white" strokeWidth="0.9" strokeLinejoin="round" />
    </svg>
  );
}

/** Staked AVAX: the same mark on a dark coin with an inner ring. */
export function SavaxIcon({ size = 24 }: { size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" aria-hidden>
      <circle cx="12" cy="12" r="12" className="fill-ink" />
      <circle cx="12" cy="12" r="10.1" fill="none" stroke="white" strokeOpacity="0.28" strokeWidth="0.9" />
      <path d={MARK} fill="white" stroke="white" strokeWidth="0.9" strokeLinejoin="round" />
    </svg>
  );
}

function Stroke({ children, size = 16, ...props }: IconProps & { size?: number }) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="2"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden
      {...props}
    >
      {children}
    </svg>
  );
}

export const ArrowDownIcon = (props: IconProps & { size?: number }) => (
  <Stroke {...props}>
    <path d="M12 5v14M6.5 13.5 12 19l5.5-5.5" />
  </Stroke>
);

export const ChevronDownIcon = (props: IconProps & { size?: number }) => (
  <Stroke {...props}>
    <path d="m6 9 6 6 6-6" />
  </Stroke>
);

export const ExternalIcon = (props: IconProps & { size?: number }) => (
  <Stroke size={12} {...props}>
    <path d="M8 16 16 8M9.5 8H16v6.5" />
  </Stroke>
);

export const CheckIcon = (props: IconProps & { size?: number }) => (
  <Stroke {...props}>
    <path d="m5 12.5 4.5 4.5L19 7.5" />
  </Stroke>
);

export function Spinner({ size = 14 }: { size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" aria-hidden className="motion-safe:animate-spin">
      <circle cx="12" cy="12" r="9" stroke="currentColor" strokeOpacity="0.25" strokeWidth="3" />
      <path d="M21 12a9 9 0 0 0-9-9" stroke="currentColor" strokeWidth="3" strokeLinecap="round" />
    </svg>
  );
}
