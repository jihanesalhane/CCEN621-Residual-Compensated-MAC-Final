import sys

def analyze(filename):
    signals = {}
    widths = {}
    previous = {}
    toggles = {}
    changes = {}
    scope = []

    with open(filename, "r") as f:
        lines = f.readlines()

    header = True

    for line in lines:
        line = line.strip()
        if not line:
            continue

        parts = line.split()

        if line.startswith("$scope"):
            scope.append(parts[2])
        elif line.startswith("$upscope"):
            if scope:
                scope.pop()
        elif line.startswith("$var") and len(scope) == 1:
            width = int(parts[2])
            ident = parts[3]
            name = parts[4].split("[")[0]

            if name in ("accumulator",
                        "baseline_accumulator",
                        "residual"):
                signals[ident] = name
                widths[ident] = width
                toggles[name] = 0
                changes[name] = 0
        elif line.startswith("$enddefinitions"):
            header = False
            break

    for line in lines:
        if header:
            if line.strip().startswith("$enddefinitions"):
                header = False
            continue

        line = line.strip()
        if not line or line.startswith("#") or line.startswith("$"):
            continue

        if line[0] in "bB":
            parts = line.split()
            if len(parts) < 2:
                continue
            value, ident = parts[0][1:], parts[1]
        elif line[0] in "01xXzZ":
            value, ident = line[0], line[1:]
        else:
            continue

        if ident not in signals:
            continue

        if any(c in "xXzZ" for c in value):
            previous[ident] = None
            continue

        value = value.zfill(widths[ident])
        name = signals[ident]

        if ident in previous and previous[ident] is not None:
            old = previous[ident].zfill(widths[ident])
            toggles[name] += sum(a != b for a, b in zip(old, value))
            if old != value:
                changes[name] += 1

        previous[ident] = value

    print("\nFILE:", filename)
    print("-" * 55)

    for name in ("accumulator",
                 "baseline_accumulator",
                 "residual"):
        if name in toggles:
            print(f"{name}:")
            print(f"  Bit transitions: {toggles[name]}")
            print(f"  Value changes:   {changes[name]}")
        else:
            print(name, "not found")

if __name__ == "__main__":
    for filename in sys.argv[1:]:
        analyze(filename)
