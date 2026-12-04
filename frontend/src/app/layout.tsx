import type { Metadata, Viewport } from "next";
import { Providers } from "@/components/Providers";
import "./globals.css";

export const metadata: Metadata = {
  title: "Wicket · sAVAX to AVAX now",
  description:
    "Sell BENQI sAVAX for AVAX in one transaction instead of waiting 48 hours. Depositors take on the wait and earn the fee. Demo on Avalanche Fuji.",
};

export const viewport: Viewport = {
  themeColor: "#0b0d10",
  colorScheme: "dark",
};

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="en" className="h-full antialiased">
      <body className="flex min-h-full flex-col bg-page font-sans text-ink tabular-nums">
        <Providers>{children}</Providers>
      </body>
    </html>
  );
}
