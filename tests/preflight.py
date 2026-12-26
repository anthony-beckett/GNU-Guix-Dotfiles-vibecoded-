#!/usr/bin/env python3
"""Preflight invariants for the functional Guix config repo.

Stdlib only, static, seconds to run. Each check encodes a failure
that actually happened 2026-12-21..24, so it fails in seconds
instead of after a build/boot/manual cycle. Usage: preflight.py [repo]
Exit 1 if any FAIL; WARN/INFO do not fail.
"""
import re, sys
from pathlib import Path

repo = Path(sys.argv[1] if len(sys.argv) > 1 else ".")
fails, warns = [], []

def read(p):
    f = repo / p
    return f.read_text(errors="replace") if f.exists() else ""

def check(name, ok, detail=""):
    print(f"{'PASS' if ok else 'FAIL'}  {name}" + (f" -- {detail}" if detail and not ok else ""))
    if not ok: fails.append(name)

makefile = read("Makefile")
vm = read("config/systems/thinkpad-vm.scm")
manual = read("DOCUMENTATION.org")

# 2026-12-24: make vm pointed at the real config (placeholder LUKS,
# unbootable image); then ESP label "ESP" instead of Guix's "GNU-ESP".
check("make vm builds thinkpad-vm.scm, not a real machine config",
      "image-type=qcow2-gpt config/systems/thinkpad-vm.scm" in makefile)
check("thinkpad-vm clears mapped/swap devices, no placeholder UUID",
      "(mapped-devices '())" in vm and "(swap-devices '())" in vm
      and "00000000-0000" not in vm)
check('thinkpad-vm labels are Guix_image / GNU-ESP',
      '(file-system-label "Guix_image")' in vm
      and '(file-system-label "GNU-ESP")' in vm
      and '(file-system-label "ESP")' not in vm)

# 2026-12-24: make manual died on missing host typst; tables overflowed.
check("make manual runs inside guix shell pandoc typst perl",
      "guix shell pandoc typst perl" in makefile)
check("manual table-column rewrite present", "1fr," in makefile)

# 2026-12-21/24: unresolvable package specifications in code.
code = "\n".join(p.read_text(errors="replace")
                 for p in (repo / "config").rglob("*.scm"))
for bad in ('"steam-nvidia-580"', '"cuda-toolkit"'):
    check(f"no unresolvable specification {bad} in config/", bad not in code)

# Hostnames settled 2026-12-24 must agree code <-> manual.
hosts = {}
for p in sorted((repo / "config/systems").glob("*.scm")):
    m = re.search(r'\(host-name "([^"]+)"\)', p.read_text(errors="replace"))
    if m: hosts[p.name] = m.group(1)
print("INFO  host-names in code:", hosts)
for name in ("cyberia", "lunanova", "ceres", "eris"):
    check(f"manual mentions current hostname {name}", bool(re.search(rf"\b{name}\b", manual)))
check("manual has no stale alienware-r15", "alienware-r15" not in manual,
      f"{manual.count('alienware-r15')} occurrences")

# Manual must not describe dropped/undocumented 2026-12-24 changes as current.
check("manual documents thinkpad-vm", "thinkpad-vm" in manual)
check("manual documents Guix-managed zsh (home-zsh)", "home-zsh" in manual)
# 2026-12-26: yesterday's preflight missed the diagram source and a
# stale header comment -- same drift class, other surfaces.
diagram = read("docs/diagrams/deployment-mesh.puml")
for name in ("cyberia", "lunanova", "ceres", "eris"):
    check(f"deployment diagram mentions hostname {name}", name in diagram)
check("no stale alienware-r15 in diagram or config comments",
      "alienware-r15" not in diagram and "alienware-r15" not in code)
check("manual has with-home-zsh reference entry and index line",
      "** ~with-home-zsh~ --- (config home)" in manual
      and "- ~with-home-zsh~ \u2014 (config home)" in manual)

# 2026-12-26 evening audit: morning sync missed these surfaces.
readme = read("README.org")
home_services = read("config/home/services/README.org")
class_model = read("docs/diagrams/class-model.puml")
component = read("docs/diagrams/component-machine.puml")
verification = read("docs/VERIFICATION.org")
check("README and class diagram list with-home-zsh",
      "with-home-zsh" in readme and "with-home-zsh" in class_model)
check("formed home described as zsh, not bash, in home-services README and component diagram",
      "own zsh and" in home_services and "zsh + files/" in component
      and "bash + files/" not in component)
check("verification ledger host-names are lunanova/ceres, not file names",
      'host-name "lunanova"' in verification
      and '"ceres" (renamed' in verification
      and 'host-name "thinkpad-t450s"' not in verification
      and '"nvidia-crt", no swap' not in verification)
check("verification formed-home import is with-home-zsh",
      "form-home, with-home-zsh, with-home-dotfiles" in verification)

# Org only, no Markdown strays.
md = [str(p.relative_to(repo)) for p in repo.rglob("*")
      if p.suffix.lower() in (".md", ".markdown")]
check("no Markdown files in repo", not md, ", ".join(md))

# Channel introductions: 40-hex commit (2026-12-10 truncated-intro bug).
ch = read("channels.scm")
for commit in re.findall(r'\(commit "([^"]+)"\)', ch):
    check(f"channel introduction commit is 40-hex ({commit[:12]}...)",
          bool(re.fullmatch(r"[0-9a-f]{40}", commit)))

# CHANGE-ME inventory is expected, but make it visible before a build.
for p in sorted((repo / "config/systems").glob("*.scm")):
    n = p.read_text(errors="replace").count("CHANGE-ME")
    if n: print(f"INFO  {p.name}: {n} CHANGE-ME markers")

print(f"\n{'FAIL' if fails else 'OK'}: {len(fails)} failing check(s)"
      + (": " + "; ".join(fails) if fails else ""))
sys.exit(1 if fails else 0)
