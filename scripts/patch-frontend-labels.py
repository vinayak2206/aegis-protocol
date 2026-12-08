#!/usr/bin/env python3
"""Shows readable event names (FLIGHT-KE123-2026-12-24) instead of 0x7f6c... on Marketplace, My policies, Oracle and Admin.
Usage: python3 scripts/patch-frontend-labels.py frontend [other-frontend-dir ...]   (safe to run twice)"""
import os, sys
def patch(path, a, b):
    s = open(path).read()
    if b in s: return "already patched"
    if a not in s: return "PATTERN NOT FOUND (file differs from expected)"
    open(path, "w").write(s.replace(a, b, 1)); return "patched"
for d in sys.argv[1:] or ["frontend"]:
    print(f"== {d}")
    f = os.path.join(d, "lib/format.ts")
    print(" format.ts import ", patch(f, 'import { formatUnits } from "viem";', 'import { formatUnits, keccak256, toBytes } from "viem";'))
    print(" format.ts label  ", patch(f, 'export const eventLabel = (id: string) => `${id.slice(0, 10)}…`;',
        'const KNOWN_EVENTS = ["FLIGHT-KE123-2026-12-24"]; // readable names for registered demo events\n'
        'const NAMES: Record<string, string> = Object.fromEntries(KNOWN_EVENTS.map((n) => [keccak256(toBytes(n)).toLowerCase(), n]));\n'
        'export const eventLabel = (id: string) => NAMES[id.toLowerCase()] ?? `${id.slice(0, 10)}…`;'))
    f = os.path.join(d, "app/oracle/page.tsx")
    print(" oracle import    ", patch(f, 'import { when, short } from "@/lib/format";', 'import { when, short, eventLabel } from "@/lib/format";'))
    print(" oracle cell      ", patch(f, '{e.id.slice(0, 14)}…</td>', '{eventLabel(e.id)}</td>'))
    f = os.path.join(d, "app/admin/page.tsx")
    print(" admin import     ", patch(f, 'import { usd } from "@/lib/format";', 'import { usd, eventLabel } from "@/lib/format";'))
    print(" admin option     ", patch(f, '{e.id.slice(0, 18)}…</option>', '{eventLabel(e.id)}</option>'))
print("Now rebuild the site: npm.cmd run build  (in the Windows copy)")
