"""Reads lcov files (scripts/coverage.sh) and prints line coverage: one row per package (the
lcov file's name), then the least covered files of 50 lines or more."""
import os
import sys


def read(path):
    files, name, found, hit = {}, None, 0, 0
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line.startswith("SF:"):
                name, found, hit = line[3:], 0, 0
            elif line.startswith("DA:"):
                found += 1
                if int(line.split(",")[1]) > 0:
                    hit += 1
            elif line == "end_of_record" and name:
                old = files.get(name, (0, 0))
                files[name] = (max(old[0], found), max(old[1], hit))
    return files


def pct(hit, found):
    return 100.0 * hit / found if found else 100.0


def main(paths):
    if not paths:
        sys.exit("No lcov files: run scripts/coverage.sh first.")
    rows, every = [], []
    for path in sorted(paths):
        package = os.path.basename(path).removesuffix(".info")
        files = read(path)
        found = sum(f for f, _ in files.values())
        hit = sum(h for _, h in files.values())
        rows.append((package, found, hit))
        every += [(package, name, f, h) for name, (f, h) in files.items()]
    print(f"{'package':<18}{'lines':>8}{'covered':>9}")
    for package, found, hit in rows:
        print(f"{package:<18}{found:>8}{pct(hit, found):>8.1f}%")
    total_found = sum(r[1] for r in rows)
    total_hit = sum(r[2] for r in rows)
    print(f"{'all':<18}{total_found:>8}{pct(total_hit, total_found):>8.1f}%")
    print("\nLeast covered files (50 lines or more):")
    big = [e for e in every if e[2] >= 50]
    for package, name, found, hit in sorted(big, key=lambda e: pct(e[3], e[2]))[:25]:
        short = name.split("/lib/", 1)[-1]
        print(f"{pct(hit, found):6.1f}%  {found:5}  {package}: {short}")


if __name__ == "__main__":
    main(sys.argv[1:])
