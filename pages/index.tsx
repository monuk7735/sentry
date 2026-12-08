import Head from "next/head";

export default function Home() {
  return (
    <>
      <Head>
        <title>Sentry — Vigilant macOS Lock &amp; Caffeine Utility</title>
        <meta
          name="description"
          content="A lightweight, kiosk-style macOS lock screen and sleep prevention utility with Touch ID, video screensavers, and CLI monitoring."
        />
      </Head>
      <main className="min-h-screen flex flex-col items-center justify-center px-6 py-16 bg-zinc-950 text-zinc-100">
        <div className="max-w-xl w-full text-center space-y-6">
          <h1 className="text-4xl font-bold tracking-tight">Sentry</h1>
          <p className="text-zinc-400 text-base leading-relaxed">
            A vigilant macOS lock screen and sleep-prevention utility with Touch ID unlock,
            video screensavers, CLI task monitoring, and automatic Sparkle updates.
          </p>
          <div className="flex flex-wrap items-center justify-center gap-3 pt-2">
            <a
              href="https://github.com/monuk7735/sentry/releases/latest"
              className="px-5 py-2.5 rounded-xl bg-blue-600 hover:bg-blue-500 text-white font-semibold text-sm transition"
            >
              Download Latest Release
            </a>
            <a
              href="https://github.com/monuk7735/sentry"
              className="px-5 py-2.5 rounded-xl bg-zinc-800 hover:bg-zinc-700 text-zinc-100 font-semibold text-sm transition"
            >
              View on GitHub
            </a>
          </div>
        </div>
      </main>
    </>
  );
}
