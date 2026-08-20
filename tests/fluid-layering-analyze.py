#!/usr/bin/env python3
import sys
from collections import Counter
from pathlib import Path
from PIL import Image


def near_white(pixel):
    return min(pixel[:3]) >= 230


def differs_from_background(pixel):
    return any(abs(pixel[channel] - (23, 25, 32)[channel]) >= 2 for channel in range(3))


def channel_span(region):
    pixels = [pixel[:3] for pixel in region.get_flattened_data() if not near_white(pixel)]
    return max(
        max(pixel[channel] for pixel in pixels) - min(pixel[channel] for pixel in pixels)
        for channel in range(3)
    )


for image_path in sys.argv[1:]:
    image = Image.open(image_path).convert("RGBA")
    tag = Path(image_path).stem
    solid_mode = "-solid" in tag
    if image.size != (1920, 1080):
        raise SystemExit(f"fluid-layering: unexpected image size {image.size}")

    # The explicit 320x100 button is centered on each fixed 1920x1080 output.
    icon = image.crop((850, 505, 910, 575))
    label = image.crop((905, 505, 1095, 575))
    interior = image.crop((808, 498, 1112, 582))
    border_regions = [
        image.crop((800, 490, 1120, 496)),
        image.crop((800, 584, 1120, 590)),
        image.crop((800, 490, 806, 590)),
        image.crop((1114, 490, 1120, 590)),
    ]

    icon_white = sum(near_white(pixel) for pixel in icon.get_flattened_data())
    text_white = sum(near_white(pixel) for pixel in label.get_flattened_data())
    border_white = sum(
        near_white(pixel)
        for region in border_regions
        for pixel in region.get_flattened_data()
    )
    fluid_pixels = sum(
        max(abs(pixel[channel] - (23, 25, 32)[channel]) for channel in range(3)) >= 4
        and not near_white(pixel)
        for pixel in interior.get_flattened_data()
    )

    perimeter = (
        [image.getpixel((x, 0)) for x in range(image.width)]
        + [image.getpixel((x, image.height - 1)) for x in range(image.width)]
        + [image.getpixel((0, y)) for y in range(1, image.height - 1)]
        + [image.getpixel((image.width - 1, y)) for y in range(1, image.height - 1)]
    )
    edge_leak_pixels = sum(differs_from_background(pixel) for pixel in perimeter)
    edge_inner = image.crop((2, 300, 12, 520))
    edge_inner_fluid_pixels = sum(
        differs_from_background(pixel) for pixel in edge_inner.get_flattened_data()
    )
    switch_track = image.crop((726, 710, 778, 754))
    switch_knob = image.crop((804, 716, 828, 748))
    badge_fill = image.crop((1038, 698, 1058, 766))
    badge_text = image.crop((1054, 711, 1092, 755))
    switch_span = channel_span(switch_track)
    badge_span = channel_span(badge_fill)
    switch_solid = Counter(pixel[:3] for pixel in switch_knob.get_flattened_data()).most_common(1)[0][1]
    badge_white = sum(near_white(pixel) for pixel in badge_text.get_flattened_data())
    print(
        f"fluid-layering[{tag}]: icon-white={icon_white} "
        f"text-white={text_white} border-white={border_white} "
        f"fluid-pixels={fluid_pixels} edge-leak={edge_leak_pixels} "
        f"edge-inner-fluid={edge_inner_fluid_pixels} switch-span={switch_span} "
        f"switch-solid={switch_solid} badge-span={badge_span} badge-white={badge_white}"
    )
    if icon_white < 50:
        raise SystemExit(f"fluid-layering[{tag}]: shader covers button icon")
    if text_white < 300:
        raise SystemExit(f"fluid-layering[{tag}]: shader covers button text")
    if border_white < 500:
        raise SystemExit(f"fluid-layering[{tag}]: shader covers button border")
    if not solid_mode and fluid_pixels < 1000:
        raise SystemExit(f"fluid-layering[{tag}]: fluid field is missing")
    if solid_mode and fluid_pixels < 1000:
        raise SystemExit(f"fluid-layering[{tag}]: solid state fill is missing")
    if not solid_mode and switch_span < 6:
        raise SystemExit(f"fluid-layering[{tag}]: checked switch has no fluid fill")
    if not solid_mode and badge_span < 6:
        raise SystemExit(f"fluid-layering[{tag}]: language badge has no fluid fill")
    if switch_solid < 500:
        raise SystemExit(f"fluid-layering[{tag}]: shader covers the switch knob")
    if badge_white < 100:
        raise SystemExit(f"fluid-layering[{tag}]: shader covers the language label")
    if solid_mode and edge_inner_fluid_pixels:
        raise SystemExit(f"fluid-layering[{tag}]: disabled shader surface is still visible")
    if not solid_mode and tag == "fluid-layering" and edge_leak_pixels:
        raise SystemExit(f"fluid-layering[{tag}]: shader leaks onto monitor perimeter")
    if not solid_mode and tag == "fluid-layering" and edge_inner_fluid_pixels < 100:
        raise SystemExit(f"fluid-layering[{tag}]: edge guard removed the nearby fluid field")
