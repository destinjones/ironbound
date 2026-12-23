"""Generates the Zone ground textures used by source/shaders/3d/desert_terrain.gdshader
(and by water.gdshader for its duckweed). Everything is drawn by this script, nothing is
scanned or painted, and every image tiles without seams: shapes wrap around the edges and
the noise is filtered through an FFT, which is periodic by construction.

The channels are data, not colours: the shader tints them with the look's palette, so one
set of textures serves every look.

  ground_litter.png  R leaf tone (0.5 between leaves)     G leaf height (0 = no leaf)
                     B dead grass blade value (0 = none)  A contact shadow (1 = open)
  ground_soil.png    R clod height (flat histogram)       G pebble shade (0 = none)
                     B root and twig value (0 = none)     A moss cushion height
  ground_noise.png   R, G, B three unrelated noise fields, flat histograms, so a shader
                     threshold t covers a (1 - t) share of the ground; A cracked mud
  ground_tuft.png    four tussocks of dead grass seen from the side, standing next to each
                     other, which the shader stands up on the ground. R blade value (dark at
                     the root, bleached at the tip) G coverage

Run: python3 tools/textures/make_ground_textures.py"""

import os

import numpy as np
from PIL import Image

DETAIL_SIZE = 1024
NOISE_SIZE = 512
# one of the four tussocks in ground_tuft.png
TUFT_SIZE = 128
TUFTS = 4
# metres one tile of the detail textures covers; desert_terrain.gdshader uses the same
TILE_METRES = 7.0
PX = DETAIL_SIZE / TILE_METRES  # pixels per metre

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "textures", "ground")


def spectral_noise(size, seed, falloff=2.0, lowest=2.0, highest=None):
    """seamless fractal noise, histogram-equalised to a flat 0..1"""
    rng = np.random.default_rng(seed)
    fx = np.fft.fftfreq(size, 1.0 / size)[None, :]
    fy = np.fft.fftfreq(size, 1.0 / size)[:, None]
    radius = np.sqrt(fx**2 + fy**2)
    radius[0, 0] = 1.0
    spectrum = np.fft.fft2(rng.standard_normal((size, size))) / radius**falloff
    spectrum[radius < lowest] = 0.0
    if highest is not None:
        spectrum[radius > highest] = 0.0
    noise = np.real(np.fft.ifft2(spectrum))
    ranks = np.argsort(np.argsort(noise.ravel()))
    return (ranks / (ranks.size - 1)).reshape(noise.shape)


def blur(image, sigma):
    """periodic gaussian blur"""
    size = image.shape[0]
    fx = np.fft.fftfreq(size)[None, :]
    fy = np.fft.fftfreq(size)[:, None]
    kernel = np.exp(-2.0 * (np.pi * sigma) ** 2 * (fx**2 + fy**2))
    return np.real(np.fft.ifft2(np.fft.fft2(image) * kernel))


class Canvas:
    """one value channel with a z-buffer, drawn into with shapes that wrap around"""

    def __init__(self, size, background=0.0):
        self.size = size
        self.value = np.full((size, size), background, dtype=np.float64)
        self.height = np.zeros((size, size), dtype=np.float64)

    def window(self, x, y, reach):
        """pixel offsets from (x, y) in a square of that reach, and the wrapped indices"""
        x0 = int(np.floor(x - reach))
        y0 = int(np.floor(y - reach))
        span = int(np.ceil(reach * 2.0)) + 1
        xs = np.arange(x0, x0 + span)
        ys = np.arange(y0, y0 + span)
        dx, dy = np.meshgrid(xs + 0.5 - x, ys + 0.5 - y)
        return dx, dy, np.ix_(ys % self.size, xs % self.size)

    def stamp(self, index, coverage, value, height):
        """paint where the shape stands higher than what is there"""
        current_value = self.value[index]
        current_height = self.height[index]
        top = height * coverage
        above = (top > current_height) & (coverage > 0.02)
        blend = np.clip(coverage, 0.0, 1.0)
        mixed = current_value * (1.0 - blend) + value * blend
        current_value[above] = mixed[above]
        current_height[above] = top[above]
        self.value[index] = current_value
        self.height[index] = current_height


def leaves(seed):
    """fallen leaves, one on another: tone per leaf, height per leaf"""
    rng = np.random.default_rng(seed)
    tone = Canvas(DETAIL_SIZE, 0.5)
    clumps = spectral_noise(DETAIL_SIZE, seed + 1, 1.6, 5.0)
    count = 3200
    placed = 0
    while placed < count:
        x, y = rng.uniform(0, DETAIL_SIZE, 2)
        # leaves drift into heaps
        if rng.random() > 0.35 + 0.65 * clumps[int(y), int(x)]:
            continue
        placed += 1
        half_length = rng.uniform(0.06, 0.125) * PX
        half_width = half_length * rng.uniform(0.38, 0.62)
        angle = rng.uniform(0, np.pi * 2)
        dx, dy, index = tone.window(x, y, half_length + 3)
        u = dx * np.cos(angle) + dy * np.sin(angle)
        v = -dx * np.sin(angle) + dy * np.cos(angle)
        s = u / half_length
        v = v - rng.uniform(-0.22, 0.22) * half_width * (s**2) * 2.0  # curled spine
        profile = np.clip(1.0 - s**2, 0.0, 1.0) ** 0.75 * (1.0 - 0.18 * s)
        teeth = 1.0 + 0.11 * np.sin(u * rng.uniform(0.9, 1.5) + rng.uniform(0, 6))
        width = half_width * profile * teeth
        coverage = np.clip(width - np.abs(v) + 0.5, 0.0, 1.0) * (np.abs(s) < 1.0)
        # a short stalk
        stalk = np.clip(1.2 - np.abs(v), 0.0, 1.0) * ((s <= -0.9) & (s > -1.25))
        coverage = np.maximum(coverage, stalk)
        kind = rng.random()
        if kind < 0.36:
            base = rng.uniform(0.04, 0.3)  # rotting, nearly black
        elif kind < 0.82:
            base = rng.uniform(0.35, 0.68)  # rust and brown
        else:
            base = rng.uniform(0.78, 0.98)  # fresh pale fall
        side = np.where(v > 0, 1.1, 0.88)  # the two halves catch the light differently
        edge = 1.0 - 0.3 * np.clip(np.abs(v) / np.maximum(width, 0.6), 0.0, 1.0) ** 3
        rib = 1.0 - 0.3 * np.clip(1.3 - np.abs(v), 0.0, 1.0) * (np.abs(s) < 0.8)
        value = np.clip(base * side * edge * rib, 0.0, 1.0)
        rank = rng.uniform(0.3, 1.0)
        tone.stamp(index, coverage, value, rank - 0.06 * np.abs(v) / (half_width + 1.0))
    return tone


def blade(canvas, rng, start, angle, length, width, value, rank, bend):
    """one curved, tapering blade of grass"""
    steps = max(int(length / 2.2), 4)
    point = np.array(start, dtype=np.float64)
    heading = angle
    for i in range(steps):
        t = (i + 0.5) / steps
        heading += bend / steps
        step = np.array([np.cos(heading), np.sin(heading)]) * (length / steps)
        following = point + step
        half = max(width * (1.0 - t * 0.75) * 0.5, 0.55)
        middle = (point + following) * 0.5
        dx, dy, index = canvas.window(middle[0], middle[1], length / steps + half + 2)
        ax = dx + middle[0] - point[0]
        ay = dy + middle[1] - point[1]
        along = np.clip((ax * step[0] + ay * step[1]) / max(step @ step, 1e-6), 0.0, 1.0)
        distance = np.hypot(ax - along * step[0], ay - along * step[1])
        coverage = np.clip(half - distance + 0.5, 0.0, 1.0)
        # dark at the root, bleached at the tip
        shade = value * (0.45 + 0.85 * t) * (1.0 - 0.25 * np.clip(distance / half, 0.0, 1.0))
        canvas.stamp(index, coverage, np.clip(shade, 0.0, 1.0), rank + 0.03 * t)
        point = following


def grass(seed):
    """dead grass: tussocks that have collapsed outwards, over straw combed flat by the wind.
    The blades are drawn broader than life so that they still read as blades from the camera"""
    rng = np.random.default_rng(seed)
    canvas = Canvas(DETAIL_SIZE)
    comb = spectral_noise(DETAIL_SIZE, seed + 1, 2.2, 3.0)
    thick = spectral_noise(DETAIL_SIZE, seed + 2, 1.7, 6.0)
    count = 0
    while count < 1300:
        x, y = rng.uniform(0, DETAIL_SIZE, 2)
        if rng.random() > 0.2 + 0.8 * thick[int(y), int(x)]:
            continue
        count += 1
        # flattened by the wind and the snow: neighbours lie the same way
        angle = comb[int(y), int(x)] * np.pi * 0.9 + rng.normal(0.0, 0.16)
        blade(
            canvas,
            rng,
            (x, y),
            angle,
            rng.uniform(0.25, 0.55) * PX,
            rng.uniform(4.0, 6.0),
            rng.uniform(0.4, 0.85),
            rng.uniform(0.2, 0.55),
            rng.normal(0.0, 0.5),
        )
    for _tuft in range(130):
        x, y = rng.uniform(0, DETAIL_SIZE, 2)
        base = rng.uniform(0.66, 1.0)
        lean = rng.uniform(0, np.pi * 2)
        size = rng.uniform(0.65, 1.25)
        for i in range(rng.integers(11, 19)):
            # spread all round, longest on the side it fell towards
            angle = lean + i * 2.4 + rng.normal(0, 0.25)
            reach = 1.0 + 0.45 * np.cos(angle - lean)
            root = (x + rng.normal(0, 3.5), y + rng.normal(0, 3.5))
            blade(
                canvas,
                rng,
                root,
                angle,
                rng.uniform(0.13, 0.23) * PX * size * reach,
                rng.uniform(5.0, 7.0),
                np.clip(base * rng.uniform(0.75, 1.15), 0.3, 1.0),
                rng.uniform(0.6, 0.95),
                rng.normal(0.0, 0.9),
            )
    return canvas


def pebbles(seed):
    """gravel and broken stone, lit from the upper left"""
    rng = np.random.default_rng(seed)
    canvas = Canvas(DETAIL_SIZE)
    grain = spectral_noise(DETAIL_SIZE, seed + 1, 0.8, 20.0)
    radii = np.concatenate(
        [rng.uniform(0.011, 0.028, 4200), rng.uniform(0.028, 0.06, 620), rng.uniform(0.06, 0.12, 60)]
    )
    rng.shuffle(radii)
    for radius in radii * PX:
        x, y = rng.uniform(0, DETAIL_SIZE, 2)
        angle = rng.uniform(0, np.pi)
        squash = rng.uniform(0.6, 1.0)
        dx, dy, index = canvas.window(x, y, radius * 1.3 + 2)
        u = dx * np.cos(angle) + dy * np.sin(angle)
        v = (-dx * np.sin(angle) + dy * np.cos(angle)) / squash
        polar = np.arctan2(v, u)
        # lumpy, angular outline
        sides = rng.integers(3, 7)
        outline = radius * (
            1.0
            + 0.08 * np.cos(polar * sides + rng.uniform(0, 6))
            + 0.05 * np.cos(polar * 2 + rng.uniform(0, 6))
        )
        distance = np.hypot(u, v)
        coverage = np.clip(outline - distance + 0.5, 0.0, 1.0)
        relative = np.clip(distance / outline, 0.0, 1.0)
        light = (-dx - dy) / (radius * 1.41)
        value = rng.uniform(0.42, 0.75) + 0.3 * light * relative - 0.12 * relative**4
        value = value + (grain[index] - 0.5) * 0.2
        canvas.stamp(
            index, coverage, np.clip(value, 0.12, 1.0), rng.uniform(0.3, 0.9) + 0.1 * (1 - relative)
        )
    return canvas


def root_path(canvas, rng, start, heading, length, width, depth):
    """a root or fallen branch that wanders, tapers and forks"""
    point = np.array(start, dtype=np.float64)
    outset = heading
    travelled = 0.0
    stride = 5.0
    drift = 0.0
    while travelled < length:
        t = travelled / length
        # wander, but keep pulling back to the way it set out so that it never curls up
        drift = drift * 0.6 + rng.normal(0.0, 0.11)
        heading += drift + 0.12 * np.sin(outset - heading)
        step = np.array([np.cos(heading), np.sin(heading)]) * stride
        following = point + step
        half = max(width * (1.0 - t * 0.8) * 0.5, 0.7)
        middle = (point + following) * 0.5
        dx, dy, index = canvas.window(middle[0], middle[1], stride + half + 2)
        ax = dx + middle[0] - point[0]
        ay = dy + middle[1] - point[1]
        along = np.clip((ax * step[0] + ay * step[1]) / (step @ step), 0.0, 1.0)
        distance = np.hypot(ax - along * step[0], ay - along * step[1])
        coverage = np.clip(half - distance + 0.5, 0.0, 1.0)
        round_shade = np.sqrt(np.clip(1.0 - (distance / (half + 0.5)) ** 2, 0.0, 1.0))
        bark = 0.9 + 0.2 * np.sin(travelled * 0.21 + distance)
        value = np.clip((0.3 + 0.6 * round_shade) * bark, 0.0, 1.0)
        canvas.stamp(index, coverage, value, 0.3 + 0.6 * round_shade * min(width / 12.0, 1.0))
        point = following
        travelled += stride
        if depth > 0 and rng.random() < 0.055:
            side = rng.choice([-1.0, 1.0]) * rng.uniform(0.5, 1.2)
            root_path(
                canvas,
                rng,
                point,
                heading + side,
                (length - travelled) * rng.uniform(0.4, 0.8) + 14.0,
                width * (1.0 - t * 0.8) * 0.65,
                depth - 1,
            )


def roots(seed):
    rng = np.random.default_rng(seed)
    canvas = Canvas(DETAIL_SIZE)
    for _root in range(34):
        root_path(
            canvas,
            rng,
            rng.uniform(0, DETAIL_SIZE, 2),
            rng.uniform(0, np.pi * 2),
            rng.uniform(1.0, 2.6) * PX,
            rng.uniform(7.0, 15.0),
            2,
        )
    for _twig in range(420):
        root_path(
            canvas,
            rng,
            rng.uniform(0, DETAIL_SIZE, 2),
            rng.uniform(0, np.pi * 2),
            rng.uniform(0.1, 0.4) * PX,
            rng.uniform(2.0, 3.6),
            1,
        )
    return canvas


def moss(seed):
    """soft cushions, many small domes crowded into clumps"""
    rng = np.random.default_rng(seed)
    height = np.zeros((DETAIL_SIZE, DETAIL_SIZE))
    canvas = Canvas(DETAIL_SIZE)
    clumps = spectral_noise(DETAIL_SIZE, seed + 1, 1.8, 6.0)
    count = 0
    while count < 17000:
        x, y = rng.uniform(0, DETAIL_SIZE, 2)
        here = clumps[int(y), int(x)]
        if rng.random() > 0.08 + 0.92 * here**2:
            continue
        count += 1
        radius = rng.uniform(0.012, 0.04) * PX
        dx, dy, index = canvas.window(x, y, radius + 1)
        dome = np.sqrt(np.clip(1.0 - (dx**2 + dy**2) / radius**2, 0.0, 1.0))
        top = dome * rng.uniform(0.35, 0.7) * (0.55 + 0.6 * here)
        height[index] = np.maximum(height[index], top)
    fibre = spectral_noise(DETAIL_SIZE, seed + 2, 0.4, 90.0)
    broad = blur(height, 9.0)
    result = height * 0.55 + broad * 0.65 + (fibre - 0.5) * 0.08 + (clumps - 0.5) * 0.3
    low, high = np.percentile(result, [1.0, 99.3])
    return np.clip((result - low) / (high - low), 0.0, 1.0)


def clods(seed):
    """the bare earth: lumps and hollows, with a flat histogram"""
    rough = spectral_noise(DETAIL_SIZE, seed, 1.7, 4.0)
    fine = spectral_noise(DETAIL_SIZE, seed + 1, 0.9, 40.0)
    rng = np.random.default_rng(seed + 2)
    lumps = Canvas(DETAIL_SIZE)
    for _lump in range(5200):
        x, y = rng.uniform(0, DETAIL_SIZE, 2)
        radius = rng.uniform(0.012, 0.045) * PX
        dx, dy, index = lumps.window(x, y, radius + 1)
        dome = np.sqrt(np.clip(1.0 - (dx**2 + dy**2) / radius**2, 0.0, 1.0))
        lumps.height[index] = np.maximum(lumps.height[index], dome * rng.uniform(0.4, 1.0))
    height = rough * 0.6 + fine * 0.14 + lumps.height * 0.3
    ranks = np.argsort(np.argsort(height.ravel()))
    return (ranks / (ranks.size - 1)).reshape(height.shape)


def cracks(size, seed, cells=13):
    """dried mud: the borders of warped cells, broken here and there"""
    rng = np.random.default_rng(seed)
    step = size / cells
    jitter = rng.uniform(0.1, 0.9, (cells, cells, 2))
    warp_x = (spectral_noise(size, seed + 1, 1.8, 4.0) - 0.5) * step * 0.6
    warp_y = (spectral_noise(size, seed + 2, 1.8, 4.0) - 0.5) * step * 0.6
    ys, xs = np.mgrid[0:size, 0:size].astype(np.float64)
    xs = (xs + warp_x) % size
    ys = (ys + warp_y) % size
    cell_x = (xs // step).astype(int)
    cell_y = (ys // step).astype(int)
    nearest = np.full((size, size), 1e9)
    second = np.full((size, size), 1e9)
    for j in (-2, -1, 0, 1, 2):
        for i in (-2, -1, 0, 1, 2):
            cx = cell_x + i
            cy = cell_y + j
            px = (cx + jitter[cy % cells, cx % cells, 0]) * step
            py = (cy + jitter[cy % cells, cx % cells, 1]) * step
            distance = np.hypot(xs - px, ys - py)
            closer = distance < nearest
            second = np.where(closer, nearest, np.minimum(second, distance))
            nearest = np.where(closer, distance, nearest)
    edge = second - nearest
    widths = 1.2 + 4.0 * spectral_noise(size, seed + 3, 1.6, 6.0) ** 2
    line = np.clip(1.0 - edge / widths, 0.0, 1.0)
    gaps = np.clip((spectral_noise(size, seed + 4, 1.5, 8.0) - 0.18) * 5.0, 0.0, 1.0)
    return line * gaps


def tussocks(seed):
    """dead grass still standing: blades fan up out of one root and nod over at the tips.
    Broad for their length, so that they stay blades from the camera's distance"""
    rng = np.random.default_rng(seed)
    size = TUFT_SIZE
    value = np.zeros((size, size * TUFTS))
    cover = np.zeros((size, size * TUFTS))
    ys, xs = np.mgrid[0:size, 0:size] + 0.5
    for variant in range(TUFTS):
        shade = np.zeros((size, size))
        alpha = np.zeros((size, size))
        count = int(rng.integers(34, 46))
        for i in range(count):
            # spread the fan evenly, then loosen it
            spread = (i + rng.uniform(0.0, 1.0)) / count * 2.0 - 1.0
            x = size * 0.5 + spread * size * 0.1 + rng.normal(0.0, 3.0)
            y = size * 0.95 - abs(rng.normal(0.0, 3.0))
            heading = -np.pi / 2 + spread * 0.8 + rng.normal(0.0, 0.14)
            length = size * rng.uniform(0.42, 0.76) * (1.0 - 0.25 * abs(spread))
            droop = spread * rng.uniform(0.2, 1.7) + rng.normal(0.0, 0.25)
            width = rng.uniform(4.0, 6.5)
            tone = rng.uniform(0.6, 1.0)
            steps = 14
            for step in range(steps):
                t = (step + 0.5) / steps
                # straight from the root, bending more towards the tip
                heading += droop * 2.0 * t / steps
                nx = x + np.cos(heading) * length / steps
                ny = y + np.sin(heading) * length / steps
                half = max(width * (1.0 - 0.75 * t) * 0.5, 0.8)
                ax, ay = xs - x, ys - y
                bx, by = nx - x, ny - y
                along = np.clip((ax * bx + ay * by) / (bx * bx + by * by), 0.0, 1.0)
                distance = np.hypot(ax - along * bx, ay - along * by)
                here = np.clip(half - distance + 0.5, 0.0, 1.0)
                here[[0, -1], :] = 0.0
                here[:, [0, -1]] = 0.0
                colour = tone * (0.22 + 0.9 * t**0.7)
                colour *= 1.0 - 0.3 * np.clip((ax * -by + ay * bx) / (length / steps * half), 0.0, 1.0)
                shade = shade * (1.0 - here) + np.clip(colour, 0.0, 1.0) * here
                alpha = np.maximum(alpha, here)
                x, y = nx, ny
        # the colour runs on past the blades, or the mipmaps would darken their edges
        spread_shade = blur(shade, 2.0) / np.maximum(blur(alpha, 2.0), 1e-4)
        shade = np.where(alpha > 0.02, shade / np.maximum(alpha, 0.02), spread_shade)
        left = variant * size
        value[:, left : left + size] = np.clip(shade, 0.0, 1.0)
        cover[:, left : left + size] = alpha
    return value, cover


def save(name, channels):
    os.makedirs(OUT, exist_ok=True)
    data = np.dstack([np.clip(c * 255.0 + 0.5, 0, 255).astype(np.uint8) for c in channels])
    path = os.path.join(OUT, name)
    Image.fromarray(data, "RGBA").save(path, optimize=True)
    print("wrote", os.path.normpath(path), os.path.getsize(path) // 1024, "KB")


def main():
    leaf = leaves(11)
    straw = grass(23)
    # soft shadow that leaves and blades throw on what is under them, down and to the right
    cover = np.maximum((leaf.height > 0.05) * 1.0, (straw.height > 0.05) * 1.0)
    cast = blur(np.roll(cover, (6, 4), axis=(0, 1)), 4.5)
    open_ground = np.clip(1.0 - cast * (1.0 - cover * 0.9) * 0.85, 0.0, 1.0)
    save("ground_litter.png", [leaf.value, leaf.height, straw.value, open_ground])

    stone = pebbles(37)
    root = roots(41)
    save("ground_soil.png", [clods(53), stone.value, root.value, moss(61)])

    fields = [
        spectral_noise(NOISE_SIZE, 71, 1.9, 3.0),
        spectral_noise(NOISE_SIZE, 72, 1.9, 3.0),
        spectral_noise(NOISE_SIZE, 73, 1.8, 3.0),
    ]
    save("ground_noise.png", fields + [cracks(NOISE_SIZE, 79)])

    value, cover = tussocks(83)
    save("ground_tuft.png", [value, cover, np.zeros_like(value), np.ones_like(value)])


if __name__ == "__main__":
    main()
