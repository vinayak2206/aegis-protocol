/** @type {import('next').NextConfig} */
module.exports = {
  reactStrictMode: true,
  // The frontend was written without a compiler available; run `npx tsc --noEmit` and fix, then remove this line.
  typescript: { ignoreBuildErrors: true },
  eslint: { ignoreDuringBuilds: true },
};
