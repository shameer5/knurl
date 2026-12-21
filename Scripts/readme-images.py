#!/usr/bin/env python3
"""Makes the pictures in docs/images from the app's own views.

    swift build
    python3 Scripts/readme-images.py .build/debug/Knurl

The dev build renders its views off screen (--snapshot); this trims them, rounds their corners and puts the
frames of the slide together. Needs Pillow (pip install pillow). Off screen there is no Liquid Glass, so the
pictures show the meter, the labels and the buttons in their plain form.
"""
import io, pathlib, subprocess, sys, tempfile
from PIL import Image, ImageCms, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "docs" / "images"
# Render name -> picture name.
SCREENS = {
    "settings-corner-runshortcut": "settings",
    "onboarding-2-fit-measured": "tour-fit",
    "onboarding-5-taps-on": "tour-taps",
    "settings-unlock-sheet": "unlock-warning",
}
FRAMES = 16
SRGB = ImageCms.createProfile("sRGB")


def render(path):
    """A render carries the colour profile of the display it was made for, serial number and all. Convert it to
    sRGB and drop the profile: the colours are then the same in every browser, and no picture names a display."""
    image = Image.open(path)
    profile = image.info.get("icc_profile")
    alpha = image.getchannel("A") if "A" in image.getbands() else None
    image = image.convert("RGB")
    if profile:
        image = ImageCms.profileToProfile(image, ImageCms.ImageCmsProfile(io.BytesIO(profile)), SRGB)
    image.info.clear()
    if alpha:
        image.putalpha(alpha)
    return image


def card(image, dark, radius=36):
    """Rounded corners and a hairline, so a render sits on any page colour the way a window would."""
    image = image.convert("RGBA")
    w, h = image.size
    k = 4  # draw the masks large and shrink them, for smooth corners

    def rounded(inset):
        mask = Image.new("L", (w * k, h * k), 0)
        ImageDraw.Draw(mask).rounded_rectangle((inset * k, inset * k, (w - inset) * k - 1, (h - inset) * k - 1),
                                               (radius - inset) * k, fill=255)
        return mask.resize((w, h), Image.LANCZOS)

    outer, inner = rounded(0), rounded(2)
    ring = Image.eval(Image.merge("L", [outer]), lambda v: v)
    ring.paste(0, mask=inner)
    line = Image.new("RGBA", (w, h), (255, 255, 255, 0) if dark else (0, 0, 0, 0))
    line.putalpha(ring.point(lambda v: int(v * (0.11 if dark else 0.13))))
    image = Image.alpha_composite(image, line)
    image.putalpha(outer)
    return image


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as folder:
        renders = pathlib.Path(folder)
        subprocess.run([sys.argv[1], "--snapshot", folder, "readme", *SCREENS, "--both"],
                       check=True, stdout=subprocess.DEVNULL)

        icon = Image.open(ROOT / "Resources" / "AppIcon-1024.png").convert("RGBA")
        icon.resize((256, 256), Image.LANCZOS).save(OUT / "icon.png", optimize=True)

        for mode in ("dark", "light"):
            dark = mode == "dark"
            # One slide up the right edge and back down, held at each end. Lossless: the lossy encoder smears the
            # soft shadows from one frame into the next.
            frames = [card(render(renders / f"readme-slide-{i:02d}-{mode}.png"), dark) for i in range(FRAMES)]
            there_and_back = frames + frames[-2:0:-1]
            pauses = [900] + [50] * (FRAMES - 2) + [1100] + [50] * (FRAMES - 2)
            there_and_back[0].save(OUT / f"hero-{mode}.webp", save_all=True, append_images=there_and_back[1:],
                                   duration=pauses, loop=0, lossless=True, quality=80, method=6)

            for shot, name in SCREENS.items():
                card(render(renders / f"{shot}-{mode}.png"), dark).save(OUT / f"{name}-{mode}.png", optimize=True)

            # The sheet has an empty label column and header row; trim them to the margin the other sides have.
            sheet = render(renders / f"readme-styles-{mode}.png")
            card(sheet.crop((160, 24, sheet.width, sheet.height)), dark).save(OUT / f"styles-{mode}.png", optimize=True)

    for path in sorted(OUT.iterdir()):
        print(f"{path.stat().st_size // 1024:5d} KB  {path.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
