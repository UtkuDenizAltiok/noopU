"""Expected decimal labels, using integers only. No binary floating-point operations."""
total, digest = 0, 0


def check(n):
    global total, digest
    for signed in [False, True]:
        if n is None:
            label = "—"
        else:
            sign = "-" if n < 0 else "+" if signed else ""
            label = f"{sign}{abs(n) // 10}.{abs(n) % 10}"
        for b in (label + "\n").encode("utf-8"):
            digest = (digest * 31 + b) % 2**64
        total += 1


for i in range(-12800, 12801):
    magnitude = (abs(i) + 5) // 10
    check(-magnitude if i < 0 else magnitude)
for whole in range(1280):
    for n in (whole, whole + 1, whole + 1):
        check(n)
        check(-n)
for _ in range(5):
    check(None)
check(0)
print(total, format(digest, "x"))
