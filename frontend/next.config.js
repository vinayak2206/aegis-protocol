/** @type {import('next').NextConfig} */
module.exports = {
  reactStrictMode: true,
  // Written without a compiler available; run `npx tsc --noEmit`, fix, then remove this line.
  typescript: { ignoreBuildErrors: true },
  eslint: { ignoreDuringBuilds: true },
  webpack: (config) => {
    config.externals.push("pino-pretty", "encoding"); // optional deps of wallet libraries; not needed
    return config;
  },
};
