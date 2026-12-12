export function Logo({ size = 32 }: { size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 32 32" aria-hidden="true" className="logo">
      <defs>
        <linearGradient id="hv-grad" x1="0" y1="0" x2="1" y2="1">
          <stop offset="0" stopColor="#5ff5e4" />
          <stop offset="1" stopColor="#0aa89b" />
        </linearGradient>
      </defs>
      <path d="M16 2l12 7v14l-12 7L4 23V9z" fill="url(#hv-grad)" />
      <path d="M16 9l6 3.5v7L16 23l-6-3.5v-7z" fill="#04100f" opacity="0.85" />
    </svg>
  );
}
