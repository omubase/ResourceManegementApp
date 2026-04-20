import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "Resource Management App",
  description: "組織・業務・予定・備品を一元管理",
};

export default function RootLayout({
  children,
}: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="ja">
      <body className="min-h-screen bg-slate-50 text-slate-900 antialiased">
        {children}
      </body>
    </html>
  );
}
