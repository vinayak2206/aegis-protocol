import type { Config } from "tailwindcss";
export default {
  content: ["./app/**/*.{ts,tsx}", "./components/**/*.{ts,tsx}"],
  theme: {
    extend: {
      colors: {
        navy: { 950: "#08101d", 900: "#0b1526", 800: "#111d33", 700: "#1a2a47" },
        teal: { 400: "#2dd4bf", 500: "#14b8a6" },
        ink: { DEFAULT: "#e6edf7", dim: "#93a4bf" },
      },
      fontFamily: { sans: ["Segoe UI", "ui-sans-serif", "system-ui", "sans-serif"], mono: ["Consolas", "ui-monospace", "monospace"] },
    },
  },
  plugins: [],
} satisfies Config;
