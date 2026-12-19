"""Optional artwork refresh: run with python3 and Pillow on macOS."""
from pathlib import Path
from subprocess import run
from tempfile import TemporaryDirectory
from PIL import Image, ImageDraw, ImageFilter

artwork = Path(__file__).resolve().parent
assets = artwork.parent.parent / "dijiang-ark-seedream-5-5"
size = (1024, 1024)
image = Image.new("RGBA", size)


def shadow(mask, offset, blur, opacity):
    layer = Image.new("RGBA", size, "#70270F")
    layer.putalpha(mask.filter(ImageFilter.GaussianBlur(blur)).point(lambda v: v * opacity))
    image.alpha_composite(layer, dest=offset)


# Leave standard breathing room around a softly bevelled cream tile.
tile = Image.new("L", size)
ImageDraw.Draw(tile).rounded_rectangle((100, 100, 924, 924), 185, fill=255)
shadow(tile, (0, 16), 22, 0.19)
shadow(tile, (0, 4), 4, 0.11)
gradient = Image.linear_gradient("L").resize(size)
plate = Image.composite(Image.new("RGBA", size, "#FFD494"),
                        Image.new("RGBA", size, "#FFFEF5"), gradient)
ImageDraw.Draw(plate).rounded_rectangle((103, 103, 921, 921), 182, outline="#FFF6DE", width=6)
plate.putalpha(tile)
image.alpha_composite(plate)

# Use the original silhouette and retain its feather tips.
original = Image.open(assets / "stand_00.png").convert("RGBA")
pet = original.crop(original.getchannel("A").getbbox())
pet = pet.resize((728, round(728 * pet.height / pet.width)), Image.Resampling.LANCZOS)
sprite = Image.new("RGBA", size)
sprite.alpha_composite(pet, dest=((1024 - pet.width) // 2, 510 - pet.height // 2))
ground = Image.new("L", size)
ImageDraw.Draw(ground).ellipse((218, 818, 786, 864), fill=255)
shadow(ground, (0, 0), 18, 0.25)
shadow(sprite.getchannel("A"), (0, 18), 18, 0.2)
image.alpha_composite(sprite)

with TemporaryDirectory(dir=artwork) as temp:
    iconset = Path(temp) / "AppIcon.iconset"
    iconset.mkdir()
    for points in (16, 32, 128, 256, 512):
        for scale, suffix in [(1, ""), (2, "@2x")]:
            width = points * scale
            image.resize((width, width), Image.Resampling.LANCZOS).save(
                iconset / f"icon_{points}x{points}{suffix}.png")
    run(["iconutil", "-c", "icns", "-o", artwork / "AppIcon.icns", iconset], check=True)
