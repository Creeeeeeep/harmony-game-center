from PIL import Image, ImageDraw


def make_icon(size: int, with_grid: bool = True) -> Image.Image:
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    r = int(size * 0.22)
    d.rounded_rectangle([0, 0, size - 1, size - 1], radius=r, fill="#E7C48C")
    d.rounded_rectangle([0, 0, size - 1, size - 1], radius=r, outline="#C89A5B", width=max(2, size // 128))

    if with_grid:
        pad = size * 0.17
        n = 5
        gap = (size - 2 * pad) / (n - 1)
        lw = max(2, int(size * 0.007))
        for i in range(n):
            p = pad + i * gap
            d.line([(pad, p), (size - pad, p)], fill="#8C5B2E", width=lw)
            d.line([(p, pad), (p, size - pad)], fill="#8C5B2E", width=lw)

        stones = [(1, 1, "b"), (2, 2, "w"), (3, 3, "b"), (2, 3, "w")]
        sr = gap * 0.42
        for r_, c_, kind in stones:
            cx = pad + c_ * gap
            cy = pad + r_ * gap
            d.ellipse([cx - sr, cy - sr + size * 0.006, cx + sr, cy + sr + size * 0.006], fill=(0, 0, 0, 40))
            if kind == "b":
                d.ellipse([cx - sr, cy - sr, cx + sr, cy + sr], fill="#1E1E1E")
                hr = sr * 0.3
                d.ellipse([cx - sr * 0.45 - hr, cy - sr * 0.5 - hr, cx - sr * 0.45 + hr, cy - sr * 0.5 + hr],
                          fill=(255, 255, 255, 55))
            else:
                d.ellipse([cx - sr, cy - sr, cx + sr, cy + sr], fill="#F7F5F0", outline="#B8B0A2",
                          width=max(1, size // 256))
    return img


if __name__ == "__main__":
    import os
    base = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    targets = [
        (os.path.join(base, "AppScope", "resources", "base", "media", "app_icon.png"), 512, True),
        (os.path.join(base, "entry", "src", "main", "resources", "base", "media", "startIcon.png"), 512, True),
    ]
    for path, size, grid in targets:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        make_icon(size, grid).save(path)
        print("written", path, os.path.getsize(path), "bytes")
