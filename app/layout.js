import "./globals.css";

export const metadata = {
  title: "Ankora — Infinora Labs",
  description: "Passkey smart wallet on Stellar (testnet). No seed phrase.",
};
export const viewport = { width: "device-width", initialScale: 1, themeColor: "#0f1115" };

export default function RootLayout({ children }) {
  return (
    <html lang="hi">
      <body>{children}</body>
    </html>
  );
}
