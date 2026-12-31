import subprocess
import sys
from functools import lru_cache
from multiprocessing import Pool
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

WIDTH, HEIGHT = 1440, 960
CARD = (1080, 714)
CARD_TOP = 212
RATE = 30
FADE = 0.4
SHOTS = Path(".build/tour")
IMAGES = Path("img")
WHITE = (245, 246, 250)
MUTED = (164, 170, 186)
WHOLE = (0.5, 0.5, 1.0)

SCENES = [
    ("intro", 2.4, "MonoPod", "Native iPod manager for macOS", None, WHOLE, WHOLE),
    ("songs", 3.4, "Your whole library, one window", "Format, bitrate, lyrics and duration at a glance", None, WHOLE, (0.58, 0.40, 1.12)),
    ("albums", 3.0, "Albums the way they should look", "Grid or list, with missing covers found for you", None, WHOLE, (0.58, 0.46, 1.10)),
    ("album", 2.8, "Play, shuffle or export", "Every album is one click away from your Mac", None, WHOLE, (0.56, 0.42, 1.14)),
    ("artists", 2.8, "Full discographies", "Artists on the left, albums and songs on the right", None, WHOLE, (0.60, 0.44, 1.10)),
    ("playlists", 2.6, "Playlists for every mood", "Music, video and smart playlists side by side", None, WHOLE, (0.58, 0.40, 1.10)),
    ("smart-playlist", 3.0, "Smart playlists on the iPod", "Rules the device understands and plays natively", None, WHOLE, (0.50, 0.48, 1.20)),
    ("podcasts", 2.8, "Podcasts without iTunes", "RSS and Apple Podcasts, straight to the device", None, WHOLE, (0.58, 0.42, 1.10)),
    ("audiobooks", 2.8, "Audiobooks that remember", "Resume positions follow you on the click wheel", None, WHOLE, (0.58, 0.42, 1.12)),
    ("videos", 2.8, "Movies, shows and music videos", "Converted in hardware for each iPod model", None, WHOLE, (0.58, 0.46, 1.10)),
    ("disk-health", 3.0, "Know your drive is healthy", "S.M.A.R.T. attributes and a read-only surface scan", None, WHOLE, (0.50, 0.46, 1.18)),
    ("settings", 2.6, "Backup, repair and tidy up", "Restore points, duplicates, orphans and Sound Check", None, WHOLE, (0.60, 0.48, 1.10)),
    ("outro", 2.4, "Pure Swift 6.4. Zero telemetry.", "Built for Apple Silicon and macOS 27", None, WHOLE, WHOLE),
]

STILLS = (
    "songs",
    "albums",
    "artists",
    "playlists",
    "smart-playlist",
    "podcasts",
    "audiobooks",
    "videos",
    "disk-health",
    "settings",
)


@lru_cache
def font(size, weight):
    face = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", size)
    face.set_variation_by_name(weight)
    return face


@lru_cache
def backdrop():
    small = Image.new("RGB", (WIDTH // 8, HEIGHT // 8), (11, 12, 18))
    draw = ImageDraw.Draw(small)
    draw.ellipse((-30, -50, 95, 65), fill=(28, 64, 144))
    draw.ellipse((110, 48, 220, 160), fill=(86, 40, 132))
    draw.ellipse((55, 72, 135, 155), fill=(16, 62, 92))
    return small.filter(ImageFilter.GaussianBlur(24)).resize((WIDTH, HEIGHT), Image.BICUBIC)


@lru_cache
def mask(size, radius):
    big = Image.new("L", (size[0] * 2, size[1] * 2), 0)
    ImageDraw.Draw(big).rounded_rectangle((0, 0, *big.size), radius * 2, fill=255)
    return big.resize(size, Image.LANCZOS)


@lru_cache(maxsize=40)
def window(path):
    shot = Image.open(path).convert("RGBA")
    canvas = Image.new("RGBA", shot.size, (30, 31, 37, 255))
    canvas.alpha_composite(shot)
    return canvas.convert("RGB")


@lru_cache
def shots(name):
    return sorted(SHOTS.glob(f"{name}-*.png"))


@lru_cache
def shadow():
    layer = Image.new("L", (WIDTH, HEIGHT + 200), 0)
    left = (WIDTH - CARD[0]) // 2
    ImageDraw.Draw(layer).rounded_rectangle(
        (left, CARD_TOP + 24, left + CARD[0], CARD_TOP + 24 + CARD[1]), 26, fill=190
    )
    return layer.filter(ImageFilter.GaussianBlur(34)).crop((0, 0, WIDTH, HEIGHT))


def eased(value):
    value = min(max(value, 0), 1)
    return value * value * (3 - 2 * value)


def headline(image, title, detail, top, size, visible):
    layer = Image.new("RGBA", image.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    alpha = int(255 * visible)
    draw.text((WIDTH / 2, top), title, font=font(size, "Bold"), fill=(*WHITE, alpha), anchor="mm")
    draw.text(
        (WIDTH / 2, top + size * 0.95),
        detail,
        font=font(int(size * 0.44), "Regular"),
        fill=(*MUTED, alpha),
        anchor="mm",
    )
    image.paste(layer, (0, 0), layer)


def cover(image, title, detail, visible):
    logo_path = IMAGES / "logo-dark.png"
    if not logo_path.exists():
        logo_path = IMAGES / "logo.png"
    if logo_path.exists():
        icon = Image.open(logo_path).convert("RGBA")
        side = int(230 + 20 * visible)
        icon = icon.resize((side, side), Image.LANCZOS)
        icon.putalpha(icon.getchannel("A").point(lambda value: int(value * visible)))
        image.paste(icon, ((WIDTH - side) // 2, 380 - side // 2), icon)
        headline(image, title, detail, 595, 76, visible)
    else:
        headline(image, title, detail, 440, 82, visible)


def picture(name, progress, seconds, rate):
    found = shots(name)
    index = int(seconds * rate) % len(found) if rate else int(progress * len(found))
    return window(found[min(index, len(found) - 1)])


def zoomed(shot, start, end, progress):
    amount = eased(progress * 2.4 - 0.25)
    across, down, zoom = (one + (other - one) * amount for one, other in zip(start, end))
    width, height = shot.width / zoom, shot.height / zoom
    left = min(max(across * shot.width - width / 2, 0), shot.width - width)
    top = min(max(down * shot.height - height / 2, 0), shot.height - height)
    return shot.resize(CARD, Image.LANCZOS, (left, top, left + width, top + height))


def frame(job):
    index, number = job
    name, length, title, detail, rate, start, end = SCENES[index]
    seconds = number / RATE
    visible = eased(seconds / FADE) * eased((length - seconds) / FADE)
    image = backdrop().copy()
    if not shots(name):
        cover(image, title, detail, visible)
        return image.tobytes()
    card = zoomed(picture(name, seconds / length, seconds, rate), start, end, seconds / length)
    lift = int(34 * (1 - eased(seconds / FADE)))
    shade = shadow().point(lambda value: int(value * visible))
    image.paste((0, 0, 0), (0, 0), shade)
    outline = mask(CARD, 24).point(lambda value: int(value * visible))
    image.paste(card, ((WIDTH - CARD[0]) // 2, CARD_TOP + lift), outline)
    headline(image, title, detail, 84, 54, visible)
    return image.tobytes()


def still(name, target):
    found = shots(name)
    if not found:
        return
    shot = window(found[-1])
    size = (1400, round(1400 * shot.height / shot.width))
    card = shot.resize(size, Image.LANCZOS)
    image = Image.new("RGBA", size, (0, 0, 0, 0))
    image.paste(card, (0, 0), mask(size, 26))
    image.save(IMAGES / f"{target}.png", optimize=True)


def ffmpeg(*arguments):
    return ["ffmpeg", "-nostdin", "-v", "error", "-y", *map(str, arguments)]


def main():
    IMAGES.mkdir(parents=True, exist_ok=True)
    film, gif = IMAGES / "demo.mp4", IMAGES / "demo.gif"
    jobs = [
        (index, number)
        for index, scene in enumerate(SCENES)
        for number in range(round(scene[1] * RATE))
    ]
    source = ["-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{WIDTH}x{HEIGHT}", "-r", RATE, "-i", "-"]
    command = ffmpeg(
        *source,
        "-c:v", "libx264",
        "-crf", 20,
        "-pix_fmt", "yuv420p",
        "-movflags", "+faststart",
        film,
    )
    command.remove("-nostdin")
    encoder = subprocess.Popen(command, stdin=subprocess.PIPE)
    with Pool(6) as pool:
        for pixels in pool.imap(frame, jobs, chunksize=12):
            encoder.stdin.write(pixels)
    encoder.stdin.close()
    if encoder.wait():
        sys.exit("ffmpeg could not write the film")

    palette = (
        "fps=10,scale=760:-1:flags=lanczos,split[a][b];"
        "[a]palettegen=max_colors=96:stats_mode=diff[p];"
        "[b][p]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle"
    )
    subprocess.run(ffmpeg("-i", film, "-filter_complex", palette, "-loop", 0, gif), check=True)

    for name in STILLS:
        still(name, name)

    print(f"Generated {film}, {gif}, and {len(STILLS)} PNG stills in {IMAGES}")


if __name__ == "__main__":
    main()
