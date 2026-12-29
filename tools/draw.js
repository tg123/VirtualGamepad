// Draws the textures of the addon: node tools\draw.js [folder for PNG previews]
// The positions match LAYOUT in VirtualGamepad.lua. 0,0 is the middle button, and y goes up.

const fs = require("fs");
const path = require("path");
const zlib = require("zlib");

const clamp = (v, min = 0, max = 1) => Math.min(max, Math.max(min, v));
const mix = (a, b, t) => a.map((v, i) => v + (b[i] - v) * t);

// Signed distances to shapes, negative inside.
const circle = (x, y, cx, cy, r) => Math.hypot(x - cx, y - cy) - r;
function box(x, y, cx, cy, w, h, r) {
	const dx = Math.abs(x - cx) - w / 2 + r, dy = Math.abs(y - cy) - h / 2 + r;
	return Math.hypot(Math.max(dx, 0), Math.max(dy, 0)) + Math.min(Math.max(dx, dy), 0) - r;
}
// A smooth closed outline through the points.
function outline(points) {
	const line = [];
	points.forEach((p1, i) => {
		const at = (n) => points[(i + n + points.length) % points.length];
		const p0 = at(-1), p2 = at(1), p3 = at(2);
		for (let s = 0; s < 8; s++) {
			const t = s / 8;
			line.push([0, 1].map((c) => 0.5 * (2 * p1[c] + (p2[c] - p0[c]) * t
				+ (2 * p0[c] - 5 * p1[c] + 4 * p2[c] - p3[c]) * t * t
				+ (3 * p1[c] - p0[c] - 3 * p2[c] + p3[c]) * t * t * t)));
		}
	});
	return (x, y) => {
		let best = Infinity, inside = false;
		for (let i = 0, j = line.length - 1; i < line.length; j = i++) {
			const [ax, ay] = line[j], [bx, by] = line[i];
			const ex = bx - ax, ey = by - ay;
			const t = clamp(((x - ax) * ex + (y - ay) * ey) / (ex * ex + ey * ey || 1));
			best = Math.min(best, (x - ax - ex * t) ** 2 + (y - ay - ey * t) ** 2);
			if (ay > y !== by > y && x < ax + (y - ay) / ey * ex) {
				inside = !inside;
			}
		}
		return Math.sqrt(best) * (inside ? -1 : 1);
	};
}
const mirrored = (half) => [...half, ...half.slice(1, -1).reverse().map(([x, y]) => [-x, y])];

const cross = (x, y, cx, cy, size, arm, r) =>
	Math.min(box(x, y, cx, cy, size, arm, r), box(x, y, cx, cy, arm, size, r));
const shell = outline(mirrored([
	[0, 66], [40, 66], [80, 66], [112, 65], [140, 58], [162, 40], [177, 12], [188, -28], [197, -74],
	[201, -112], [196, -137], [181, -149], [164, -144], [149, -127], [133, -109], [112, -98], [80, -94], [40, -94], [0, -94],
]));
function render(width, height, scale, middle, paint) {
	const pixels = Buffer.alloc(width * height * 4);
	for (let py = 0; py < height; py++) {
		for (let px = 0; px < width; px++) {
			let color = [0, 0, 0], alpha = 0;
			const over = (c, a) => {
				a = clamp(a);
				const total = a + alpha * (1 - a);
				if (total > 0) {
					color = mix(color, c, a / total);
				}
				alpha = total;
			};
			const fill = (d, c, a = 1) => over(c, clamp(0.5 - d * scale) * a);
			const line = (d, w, c, a = 1) => fill(Math.abs(d) - w / 2, c, a);
			const shade = (d, size, a) => over([0, 0, 0], clamp(1 - d / size) ** 2 * a);
			paint((px + 0.5 - width / 2) / scale, (height / 2 - py - 0.5) / scale + middle, { fill, line, shade });
			const i = (py * width + px) * 4;
			color.forEach((v, c) => { pixels[i + c] = Math.round(clamp(v, 0, 255)); });
			pixels[i + 3] = Math.round(alpha * 255);
		}
	}
	return { width, height, pixels };
}

const BODY = [28, 27, 34], KEY = [45, 44, 54], RIM = [68, 67, 80], EDGE = [12, 12, 15], GOLD = [122, 98, 48];
const BRIGHT_GOLD = [214, 170, 74];

const gamepad = render(1024, 512, 1.8, -18, (x, y, { fill, line, shade }) => {
	const ax = Math.abs(x);
	const body = shell(x, y);
	shade(body, 5, 0.5);
	fill(body, BODY, 0.95);
	line(body + 0.9, 1.8, GOLD);

	const key = (d) => {
		shade(d, 3, 0.6);
		fill(d, KEY);
		line(d + 1.5, 0.8, RIM);
		line(d + 0.5, 1, EDGE);
	};
	key(box(ax, y, 110, 106, 60, 26, 9));
	key(box(ax, y, 110, 80, 88, 22, 8));
	key(circle(x, y, -118, 10, 24));
	key(circle(x, y, 60, -46, 24));
	for (const [cx, cy] of [[118, 39], [89, 10], [147, 10], [118, -19]]) {
		key(circle(x, y, cx, cy, 16));
	}
	for (const [cx, cy] of [[-60, -17], [-60, -71], [-87, -44], [-33, -44]]) {
		key(box(x, y, cx, cy, 26, 26, 4));
	}
	key(box(ax, y, 36, 32, 30, 20, 10));
});
// The button in the middle, which is all that is left when the pad is collapsed.
const icon = render(128, 128, 3.2, 0, (x, y, { fill, line, shade }) => {
	const disc = circle(x, y, 0, 0, 18);
	shade(disc, 2, 0.6);
	fill(disc, BODY);
	line(disc + 0.8, 1.6, BRIGHT_GOLD);
	line(disc + 2, 0.7, EDGE);

	const s = 0.063; // the outline of the pad, but small
	fill(shell(x / s, (y - 2) / s) * s, mix([190, 142, 52], [255, 222, 136], clamp((y + 7) / 13)));
	fill(cross(x, y, -5.6, 2, 5.4, 1.8, 0.4), EDGE);
	for (const [cx, cy] of [[5.8, 4.1], [3.7, 2], [7.9, 2], [5.8, -0.1]]) {
		fill(circle(x, y, cx, cy, 1), EDGE);
	}
});

// Points up. The addon turns and colors it for the D-pad.
const arrow = render(32, 32, 1, 0, (x, y, { fill }) => {
	fill(Math.max(-y - 6, (Math.abs(x) * 6 + (y - 7) * 4.5) / 7.5), [255, 255, 255]);
});

function writeTga(file, { width, height, pixels }) {
	const header = Buffer.alloc(18);
	header[2] = 2; // not compressed
	header.writeUInt16LE(width, 12);
	header.writeUInt16LE(height, 14);
	header[16] = 32;
	header[17] = 8; // bits of alpha; the first row is the bottom one
	const data = Buffer.alloc(pixels.length);
	for (let y = 0; y < height; y++) {
		for (let x = 0; x < width; x++) {
			const from = ((height - 1 - y) * width + x) * 4, to = (y * width + x) * 4;
			data[to] = pixels[from + 2];
			data[to + 1] = pixels[from + 1];
			data[to + 2] = pixels[from];
			data[to + 3] = pixels[from + 3];
		}
	}
	fs.writeFileSync(file, Buffer.concat([header, data]));
}

function writePng(file, { width, height, pixels }) {
	const chunk = (type, data) => {
		const body = Buffer.concat([Buffer.from(type), data]);
		const size = Buffer.alloc(4), crc = Buffer.alloc(4);
		size.writeUInt32BE(data.length);
		crc.writeUInt32BE(zlib.crc32(body));
		return Buffer.concat([size, body, crc]);
	};
	const header = Buffer.alloc(13);
	header.writeUInt32BE(width, 0);
	header.writeUInt32BE(height, 4);
	header.set([8, 6, 0, 0, 0], 8);
	const rows = Buffer.alloc((width * 4 + 1) * height);
	for (let y = 0; y < height; y++) {
		pixels.copy(rows, y * (width * 4 + 1) + 1, y * width * 4, (y + 1) * width * 4);
	}
	fs.writeFileSync(file, Buffer.concat([
		Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
		chunk("IHDR", header), chunk("IDAT", zlib.deflateSync(rows)), chunk("IEND", Buffer.alloc(0)),
	]));
}

for (const [name, image] of Object.entries({ Gamepad: gamepad, Icon: icon, Arrow: arrow })) {
	writeTga(path.join(__dirname, "..", "Media", name + ".tga"), image);
	if (process.argv[2]) {
		writePng(path.join(process.argv[2], name + ".png"), image);
	}
}
