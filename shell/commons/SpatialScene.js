// The live Shell and the offline preview share the same renderer. All distances
// below are in model space. Nothing reads the desktop, clock or filesystem.
function createSpatialScene() {
    const tau = 2 * Math.PI;
    const rad = Math.PI / 180;
    const white = [255, 255, 255];
    const black = [0, 0, 0];
    let g, colors, camera, options;
    let hits = [], hitLens = 0;
    // Keep just the fine and moving geometry for the chosen shape.
    let fine = null, coarse = null;
    const arcs = [];
    let previousColors = null, cachedPalette = null;

    function bound(x, low, high) {
        return Math.max(low, Math.min(high, x));
    }

    function unit(v) {
        const mag = Math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]) || 1;
        return [v[0] / mag, v[1] / mag, v[2] / mag];
    }

    function cross(a, b) {
        return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
    }

    function mix(a, b, t) {
        return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
    }

    function rgb(hex) {
        const value = parseInt(String(hex).slice(-6), 16);
        return [(value >> 16) & 255, (value >> 8) & 255, value & 255];
    }

    function pigment(role, amount) {
        const luma = role[0] * 0.24 + role[1] * 0.65 + role[2] * 0.11;
        return role.map(channel => bound(luma + amount * (channel - luma), 0, 255));
    }

    function ink(c, a) {
        return "rgba(" + Math.round(c[0]) + "," + Math.round(c[1]) + ","
            + Math.round(c[2]) + "," + (a === undefined ? 1 : bound(a, 0, 1)) + ")";
    }

    function palette(tokens) {
        const bg = rgb(tokens.surface_container);
        const fg = rgb(tokens.on_surface);
        const primary = rgb(tokens.primary);
        const secondary = rgb(tokens.secondary);
        const tertiary = rgb(tokens.tertiary);
        const dark = bg[1] < fg[1];
        // The sculpture is illuminated even in a dark scheme. Use the actual
        // tonal roles as pigments and the two ends of the ramp as light.
        const cool = pigment(dark ? primary : mix(primary, white, 0.52), dark ? 1.28 : 2.12);
        const warm = pigment(dark ? tertiary : mix(tertiary, white, 0.52), dark ? 1.23 : 2.18);
        const deep = mix(pigment(dark ? rgb(tokens.on_primary) : primary, 1.38), black, 0.52);
        return {
            bg: bg, fg: fg, dark: dark, primary: primary, secondary: secondary,
            tertiary: tertiary, contrast: rgb(tokens.on_primary),
            surface: mix(bg, fg, dark ? 0.065 : 0.025),
            cool: cool, warm: warm, deep: deep, mist: mix(cool, white, 0.83)
        };
    }

    function rotation(yaw, pitch, roll) {
        const a = Math.cos(yaw), b = Math.sin(yaw);
        const c = Math.cos(pitch), d = Math.sin(pitch);
        const e = Math.cos(roll), f = Math.sin(roll);
        return [a * e - b * d * f, -c * f, b * e + a * d * f,
                a * f + b * d * e, c * e, b * f - a * d * e,
                -b * c, d, a * c];
    }

    function rotated(m, x, y, z) {
        return [m[0] * x + m[1] * y + m[2] * z,
                m[3] * x + m[4] * y + m[5] * z,
                m[6] * x + m[7] * y + m[8] * z];
    }

    function project(v) {
        const s = camera.scale / (1 - v[2] * camera.lens);
        return [camera.cx + v[0] * s, camera.cy + v[1] * s, v[2]];
    }

    function point(x, y, z) {
        const m = camera.basis;
        const depth = m[6] * x + m[7] * y + m[8] * z;
        const s = camera.scale / (1 - depth * camera.lens);
        return [camera.cx + (m[0] * x + m[1] * y + m[2] * z) * s,
                camera.cy + (m[3] * x + m[4] * y + m[5] * z) * s, depth];
    }

    function trace(points, closed) {
        g.beginPath();
        g.moveTo(points[0][0], points[0][1]);
        for (let k = 1; k < points.length; ++k)
            g.lineTo(points[k][0], points[k][1]);
        if (closed)
            g.closePath();
    }

    function paint(points, fill, stroke, width) {
        trace(points, true);
        if (fill) {
            g.fillStyle = fill;
            g.fill();
        }
        if (stroke) {
            g.strokeStyle = stroke;
            g.lineWidth = width;
            g.stroke();
        }
    }

    function line(points, tone, width) {
        trace(points, false);
        g.strokeStyle = tone;
        g.lineWidth = width * camera.scale;
        g.stroke();
    }

    function ramp(a, b, stops) {
        const gradient = g.createLinearGradient(a[0], a[1], b[0], b[1]);
        for (let i = 0; i < stops.length; ++i)
            gradient.addColorStop(i / (stops.length - 1), stops[i]);
        return gradient;
    }

    function haze(x, y, w, h, tone, alpha) {
        g.save();
        g.translate(x, y);
        g.scale(w, h);
        const gradient = g.createRadialGradient(0, 0, 0, 0, 0, 1);
        gradient.addColorStop(0, ink(tone, alpha));
        gradient.addColorStop(0.55, ink(tone, alpha * 0.44));
        gradient.addColorStop(1, ink(tone, 0));
        g.fillStyle = gradient;
        g.fillRect(-1, -1, 2, 2);
        g.restore();
    }

    // Rounded outlines sampled before projection, so the corner foreshortening,
    // side faces and hit areas agree under both perspective and orthographic views.
    function outline(cx, cy, z, w, h, r) {
        const radius = Math.min(r, w / 2, h / 2);
        if (radius <= 0)
            return [point(cx + w / 2, cy + h / 2, z), point(cx - w / 2, cy + h / 2, z),
                    point(cx - w / 2, cy - h / 2, z), point(cx + w / 2, cy - h / 2, z)];
        const steps = radius > 10 ? (options.interactive ? 5 : 8) : radius > 4 ? 4 : 3;
        if (!arcs[steps]) {
            const samples = [];
            for (let corner = 0; corner < 4; ++corner) {
                for (let i = 0; i <= steps; ++i) {
                    const angle = (corner + i / steps) * tau / 4;
                    samples.push([corner === 0 || corner === 3 ? 1 : -1, corner < 2 ? 1 : -1,
                                  Math.cos(angle), Math.sin(angle)]);
                }
            }
            arcs[steps] = samples;
        }
        const pts = [];
        const samples = arcs[steps];
        const dx = w / 2 - radius, dy = h / 2 - radius;
        for (let i = 0; i < samples.length; ++i) {
            const a = samples[i];
            pts.push(point(cx + a[0] * dx + a[2] * radius, cy + a[1] * dy + a[3] * radius, z));
        }
        return pts;
    }

    function tile(x, y, z, w, h, r, fill) {
        const shape = outline(x, y, z, w, h, r);
        paint(shape, fill);
        return shape;
    }

    function slab(x, y, z, w, h, r, thickness, face, edge) {
        const top = outline(x, y, z, w, h, r);
        if (thickness > 0.01) {
            const base = outline(x, y, z - thickness, w, h, r);
            const shade = ramp(base[0], base[Math.floor(base.length / 2)],
                [ink(edge), ink(mix(edge, colors.deep, 0.6)), ink(mix(edge, white, 0.32))]);
            paint(base, shade);
            // Connect silhouettes, including the two arcs seen edge-on.
            for (let i = 0; i < top.length; ++i) {
                const j = (i + 1) % top.length;
                const area = (top[j][0] - top[i][0]) * (base[i][1] - top[i][1])
                    - (top[j][1] - top[i][1]) * (base[i][0] - top[i][0]);
                if (area > 0)
                    paint([top[i], top[j], base[j], base[i]], shade, shade, 0.65);
            }
        }
        paint(top, face, ink(white, 0.49), Math.max(0.65, 1.1 * camera.scale));
        return top;
    }

    function shadeBelow(x, y, w, h, depth) {
        const p = point(x, y, 0);
        const magnification = camera.scale / (1 - p[2] * camera.lens);
        haze(p[0], p[1], magnification * (w * 0.68 + depth * 26),
            magnification * (h * 0.68 + depth * 22), colors.deep, Math.min(0.57, depth * 0.75));
    }

    function hitTest(x, y) {
        for (let k = hits.length - 1; k >= 0; --k) {
            const entry = hits[k];
            const p = entry.points;
            let inside = false;
            for (let i = 0, j = p.length - 1; i < p.length; j = i++) {
                if ((p[i][1] > y) !== (p[j][1] > y) &&
                    x < (p[j][0] - p[i][0]) * (y - p[i][1]) / (p[j][1] - p[i][1]) + p[i][0])
                    inside = !inside;
            }
            if (inside)
                return entry.id;
        }
        return 0;
    }

    // Desktop artwork
    function icon(name, x, y, z, size, tone) {
        function p(a, b) {
            return point(x + size * a, y + size * b, z);
        }
        function stroke(path, thickness) {
            line(path.map(v => p(v[0], v[1])), tone, size * (thickness || 0.115));
        }
        function circle(a, b, r) {
            tile(x + size * a, y + size * b, z, size * r * 2, size * r * 2, size * r, tone);
        }
        function arc(a, b, r, start, end) {
            const pts = [];
            for (let i = 0; i <= 16; ++i) {
                const theta = start + (end - start) * i / 16;
                pts.push([a + r * Math.cos(theta), b + r * Math.sin(theta)]);
            }
            stroke(pts, 0.1);
        }
        switch (name) {
        case "wifi":
            arc(0, 0.34, 0.72, -2.36, -0.78);
            arc(0, 0.34, 0.46, -2.36, -0.78);
            circle(0, 0.3, 0.115);
            break;
        case "bluetooth":
            stroke([[-0.32, 0.31], [0.27, -0.25], [0, -0.5], [0, 0.5], [0.27, 0.25], [-0.32, -0.31]]);
            break;
        case "sun":
            circle(0, 0, 0.24);
            for (let i = 0; i < 8; ++i) {
                const a = Math.cos(i * tau / 8);
                const b = Math.sin(i * tau / 8);
                stroke([[a * 0.41, b * 0.41], [a * 0.5, b * 0.5]], 0.09);
            }
            break;
        case "volume":
            paint([p(-0.5, -0.18), p(-0.3, -0.18), p(0, -0.45),
                   p(0, 0.45), p(-0.3, 0.18), p(-0.5, 0.18)], tone);
            arc(0, 0, 0.42, -0.98, 0.98);
            break;
        case "grid":
            for (let i = 0; i < 4; ++i)
                circle(i < 2 ? -0.24 : 0.24, i % 2 ? -0.24 : 0.24, 0.18);
            break;
        case "folder":
            paint([p(-0.48, -0.38), p(-0.10, -0.38), p(0.06, -0.21),
                   p(0.48, -0.21), p(0.48, 0.34), p(-0.48, 0.34)], tone);
            break;
        case "terminal":
            stroke([[-0.38, -0.34], [-0.04, 0], [-0.38, 0.34]], 0.16);
            stroke([[0.05, 0.33], [0.42, 0.33]], 0.16);
            break;
        case "compass":
            paint([p(0.4, -0.45), p(0.17, 0.14), p(-0.4, 0.45), p(-0.17, -0.14)], tone);
            break;
        case "music":
            circle(-0.22, 0.23, 0.21);
            stroke([[-0.08, 0.24], [-0.08, -0.39], [0.31, -0.39], [0.31, -0.19]], 0.15);
            break;
        case "spark":
            paint([p(0, -0.52), p(0.15, -0.14), p(0.5, 0), p(0.15, 0.14),
                   p(0, 0.52), p(-0.15, 0.14), p(-0.5, 0), p(-0.15, -0.14)], tone);
            break;
        }
    }

    function desk(depth) {
        const c = colors;
        const r = 26 * options.corner;
        const sky = ramp(point(-120, -170, 0), point(80, 160, 0), c.dark
            ? [ink(mix(c.deep, c.cool, 0.17)), ink(mix(c.deep, c.cool, 0.7)), ink(c.warm)]
            : [ink(mix(c.cool, white, 0.33)), ink(c.mist), ink(c.warm)]);
        const outer = slab(0, 0, 0, 556, 328, r, 11 * options.perspective, sky, c.secondary);
        g.save();
        trace(outer, true);
        g.clip();
        const sun = point(65, -38, 0);
        haze(sun[0], sun[1], 210 * camera.scale, 174 * camera.scale, c.warm, 0.8);
        tile(40, -44, 0, 96, 96, 48, ink(c.mist, 0.63));
        // A topographic wallpaper made of three overlapping, projected ridges.
        const hills = [mix(c.warm, c.cool, 0.45), mix(c.deep, c.cool, 0.67), mix(c.deep, c.cool, 0.23)];
        for (let k = 0; k < hills.length; ++k) {
            const path = [];
            for (let x = -290; x <= 290; x += 8) {
                const y = 26 + k * 48 + (k - 1) * x * 0.12
                    + Math.sin(x / 70 + k * 2.3) * 29 + Math.cos(x / 48 - k * 0.94) * 13;
                path.push(point(x, y, 0));
            }
            path.push(point(290, 180, 0), point(-290, 180, 0));
            paint(path, ramp(point(-180, 0, 0), point(260, 130, 0), [
                ink(hills[k], 0.9), ink(mix(hills[k], c.deep, 0.45), 0.85), ink(hills[k])
            ]), ink(c.mist, 0.39), 0.9 * camera.scale);
        }
        const tint = ink(c.mist, c.dark ? 0.57 : 0.9);
        for (const star of [[-232, -66, 10], [1, -94, 8], [-247, 4, 5], [210, -78, 12], [-39, 58, 6]])
            icon("spark", star[0], star[1], 0, star[2], tint);
        if (depth > 0.01) {
            shadeBelow(141, 20, 187, 164, depth);
            shadeBelow(0, 131, 298, 60, depth);
            shadeBelow(-103, 53, 166, 84, depth);
        }
        g.restore();
        paint(outer, null, ink(c.mist, 0.67), camera.scale * (options.border ? 2.5 : 1.1));
        // Status rail. This is deliberately schematic and never queries system state.
        const rail = depth * 16;
        tile(-214, -138, rail, 94, 23, 12 * options.corner, ink(c.bg, 0.89));
        tile(-239, -138, rail, 22, 8, 4, ink(c.primary));
        for (let i = 0; i < 3; ++i)
            tile(-216 + i * 15, -138, rail, 7, 7, 4, ink(c.fg, 0.52));
        tile(216, -138, rail, 86, 23, 12 * options.corner, ink(c.bg, 0.89));
        icon("wifi", 193, -138, rail, 13, ink(c.fg));
        for (let i = 0; i < 3; ++i)
            tile(207 + i * 4, -136 + (2 - i) * 1.5 - 2, rail, 2.4, 4 + i * 3, 1.2, ink(c.fg));
        tile(236, -138, rail, 19, 9, 3, ink(c.fg));
        tile(236, -138, rail, 14, 5, 2, ink(c.bg));
        tile(234, -138, rail, 10, 5, 2, ink(c.fg));
        tile(248, -138, rail, 2, 4, 1, ink(c.fg));
    }

    // A broad reflection follows the camera. Shade the existing face in one
    // fill, without sampling the canvas or starting a second animation.
    function satin(x, y, z, w, h, focus) {
        const c = colors;
        const start = point(x - w, y - h, z), end = point(x + w, y + h, z);
        const face = g.createLinearGradient(start[0], start[1], end[0], end[1]);
        const center = 0.42 + 0.19 * Math.sin(camera.angle) - 0.08 * Math.sin(camera.pitch);
        const tint = mix(c.surface, c.cool, c.dark ? 0.08 : 0.15);
        face.addColorStop(0, ink(tint));
        face.addColorStop(center - 0.14, ink(c.surface, 0.97));
        face.addColorStop(center, ink(mix(tint, white, c.dark ? 0.09 : 0.52)));
        face.addColorStop(center + 0.18, ink(c.bg, 0.94));
        face.addColorStop(1, ink(mix(c.bg, c.warm, 0.12), 0.90 + 0.09 * focus));
        return face;
    }

    function controls(depth, focus) {
        const c = colors;
        const x = 134, y = -8, z = depth * 76;
        const r = 26 * options.corner;
        const shape = slab(x, y, z, 184, 166, r, 6 * options.perspective,
            satin(x, y, z, 92, 83, focus), c.secondary);
        hits.push({id: 2, points: shape});
        if (options.border)
            paint(shape, null, ink(c.fg, 0.62), 1.15 * camera.scale);
        for (let k = 0; k < 2; ++k) {
            const on = k === 0 ? options.wifi : options.bluetooth;
            const px = x + (k === 0 ? -40 : 40);
            const py = y - 44;
            const fg = on ? c.contrast : c.fg;
            const bg = on ? c.primary : mix(c.bg, c.secondary, 0.29);
            const key = tile(px, py, z, 75, 49, 18 * options.corner, ink(bg));
            icon(k === 0 ? "wifi" : "bluetooth", px - 11, py, z, 21, ink(fg));
            tile(px + 17, py, z, 14, 7, 3.5, ink(fg, 0.42));
            tile(px + (on ? 21 : 13), py, z, 9, 9, 5, ink(fg));
            if (focus > 0.9)
                hits.push({id: 10 + k, points: key});
        }
        for (let k = 0; k < 2; ++k) {
            const py = y + 5 + k * 39;
            const amount = k === 0 ? options.brightness : options.volume;
            const meter = tile(x, py, z, 155, 31, 16 * options.corner, ink(c.fg, 0.11));
            const width = 32 + 123 * amount;
            tile(x - (155 - width) / 2, py, z, width, 31, 16 * options.corner, ink(k ? c.cool : c.warm));
            icon(k ? "volume" : "sun", x - 60, py, z, 16, ink(c.deep));
            if (focus > 0.9)
                hits.push({id: 12 + k, points: meter,
                    start: point(x - 45.5, py, z), end: point(x + 77.5, py, z)});
        }
    }

    function dock(depth, focus) {
        const c = colors;
        const z = depth * 53;
        const y = 128;
        const shape = slab(0, y, z, 303, 60, 30 * options.corner, options.perspective * 5,
            satin(0, y, z, 151.5, 30, focus), c.secondary);
        hits.push({id: 3, points: shape});
        if (options.border)
            paint(shape, null, ink(c.fg, 0.62), 1.15 * camera.scale);
        const glyphs = ["grid", "folder", "terminal", "compass", "music", "spark"];
        const fills = [c.primary, c.warm, c.fg, c.cool, c.mist, c.tertiary];
        for (let k = 0; k < glyphs.length; ++k) {
            const x = -122.5 + k * 49;
            const active = k === options.app;
            const lift = active ? options.lift : 0;
            const py = y - 1 - lift * 5;
            const pz = z + depth * lift * 10;
            const size = 38 + lift * 4;
            const button = tile(x, py, pz, size, size, (k === 1 || k === 2 ? 12 : 21) * options.corner, ink(fills[k]));
            icon(glyphs[k], x, py, pz, size * 0.52, ink(k === 0 ? c.contrast : k === 2 ? c.bg : c.deep));
            if (active)
                tile(x, y + 23, z, 13, 3.5, 2, ink(c.primary));
            if (focus > 0.9)
                hits.push({id: 20 + k, points: button});
        }
    }

    // The planar mark and the mesh use the same closed curve. At zero
    // projection we draw one vector path with no lighting or depth test.
    function spine(kind, t) {
        const s = Math.sin, c = Math.cos;
        if (kind === 1) {
            const r = 2.17 + 0.73 * c(5 * t);
            return [s(t) * r, -c(t) * r, s(5 * t) * 0.63];
        }
        if (kind === 2)
            return [s(t) * 2.45, -c(t) * 2.45, s(3 * t) * 0.57];
        return [s(t) + 2 * s(2 * t), c(t) - 2 * c(2 * t), -1.04 * s(3 * t)];
    }

    function flatMark(x, y, scale, kind) {
        const path = [], inner = [];
        const steps = kind === 1 ? 140 : 120;
        for (let i = 0; i < steps; ++i) {
            const t = i * tau / steps;
            if (kind === 2) {
                // Project the rotating elliptical section onto its radius.
                const u = Math.sin(t) * scale, v = -Math.cos(t) * scale;
                const a = 1.19 * Math.cos(2 * t), b = 0.36 * Math.sin(2 * t);
                const r = Math.sqrt(a * a + b * b);
                path.push([x + u * (2.45 + r), y + v * (2.45 + r)]);
                inner.push([x + u * (2.45 - r), y + v * (2.45 - r)]);
            } else {
                const p = spine(kind, t);
                path.push([x + scale * p[0], y + scale * p[1]]);
            }
        }
        if (inner.length) {
            path.push(path[0]);
            inner.push(inner[0]);
            paint(path.concat(inner.reverse()), ink(colors.primary));
        } else {
            paint(path, null, ink(colors.primary), scale * (kind === 1 ? 1.04 : 1.46));
        }
    }

    // Sculpture geometry
    // Sweep a tube along a closed 3D curve. A continuous tangent frame avoids
    // twisting the seam. Vertex positions and normals are reused between paints.
    function mesh(kind, moving, tiny) {
        const rings = tiny ? (kind === 1 ? 40 : 36) : kind === 1 ? (moving ? 70 : 110) : moving ? 60 : 96;
        const sides = tiny ? 6 : moving ? 10 : 14;
        const vertices = [], faces = [];
        for (let i = 0; i < rings; ++i) {
            const t = tau * i / rings;
            const p = spine(kind, t);
            const a = spine(kind, t - 0.001), b = spine(kind, t + 0.001);
            const tangent = unit([b[0] - a[0], b[1] - a[1], b[2] - a[2]]);
            const u = unit([tangent[1], -tangent[0], 0]);
            const v = cross(tangent, u);
            const twist = kind === 2 ? t * 2 : 0;
            for (let j = 0; j < sides; ++j) {
                const theta = tau * j / sides;
                const ax = Math.cos(theta) * (kind === 2 ? 1.19 : kind === 1 ? 0.52 : 0.73);
                const ay = Math.sin(theta) * (kind === 2 ? 0.36 : kind === 1 ? 0.52 : 0.73);
                const du = ax * Math.cos(twist) - ay * Math.sin(twist);
                const dv = ax * Math.sin(twist) + ay * Math.cos(twist);
                vertices.push([p[0] + u[0] * du + v[0] * dv,
                               p[1] + u[1] * du + v[1] * dv,
                               p[2] + u[2] * du + v[2] * dv,
                               p[0] + u[0] * du, p[1] + u[1] * du]);
            }
        }
        for (let i = 0; i < rings; ++i) {
            for (let j = 0; j < sides; ++j) {
                const next = (i + 1) % rings;
                const a = i * sides + j, b = i * sides + (j + 1) % sides;
                const c = next * sides + (j + 1) % sides, d = next * sides + j;
                const p = vertices[a], q = vertices[b], r = vertices[d];
                const normal = unit(cross([q[0] - p[0], q[1] - p[1], q[2] - p[2]],
                                          [r[0] - p[0], r[1] - p[1], r[2] - p[2]]));
                faces.push({a: a, b: b, c: c, d: d, n: normal, depth: 0, light: "",
                            tint: 0.5 + 0.5 * Math.sin(i * tau * 3 / rings - 0.7)});
            }
        }
        // Average the adjacent faces once in model space. Both edges of
        // the closed sweep wrap, including the last section of the ribbon.
        const normals = [];
        if (!tiny) {
            for (let i = 0; i < rings; ++i) {
                for (let j = 0; j < sides; ++j) {
                    const left = (j + sides - 1) % sides;
                    const prev = (i + rings - 1) % rings;
                    const a = faces[i * sides + j].n, b = faces[i * sides + left].n;
                    const c = faces[prev * sides + j].n, d = faces[prev * sides + left].n;
                    normals.push(unit([a[0] + b[0] + c[0] + d[0], a[1] + b[1] + c[1] + d[1],
                                       a[2] + b[2] + c[2] + d[2]]));
                }
            }
        }
        return {kind: kind, tiny: tiny, vertices: vertices, faces: faces, normals: normals,
                projected: vertices.map(() => [0, 0, 0, 0, ""]), visible: []};
    }

    function illuminate(f, n, z, sample) {
        const c = colors;
        const key = Math.max(0, -0.39 * n[0] - 0.76 * n[1] + 0.48 * n[2]);
        const rim = Math.pow(1 - Math.max(n[2], 0), 2);
        const specular = Math.pow(Math.max(0, -0.21 * n[0] - 0.41 * n[1] + 0.887 * n[2]), 18);
        const reflection = Math.pow(Math.max(0, 0.58 * n[0] + 0.69 * n[1] + 0.43 * n[2]), 9);
        const tint = f.tint * 0.92;
        const shade = bound(0.18 + key * 0.87 + bound(z / 255, -0.18, 0.18), 0, 1);
        const light = bound(0.05 + rim * 0.39 + specular * 0.88, 0, 1);
        const w = camera.projection * (1 - light);
        const bounce = w * reflection * 0.8;
        const deep = (w - bounce) * (1 - shade);
        const warm = bounce + (w - bounce) * shade * tint;
        const cool = w - deep - warm;
        const base = 1 - camera.projection;
        const flash = 255 * light * camera.projection;
        const r = bound(flash + base*c.primary[0] + deep*c.deep[0] + warm*c.warm[0] + cool*c.cool[0], 0, 255);
        const g0 = bound(flash + base*c.primary[1] + deep*c.deep[1] + warm*c.warm[1] + cool*c.cool[1], 0, 255);
        const b = bound(flash + base*c.primary[2] + deep*c.deep[2] + warm*c.warm[2] + cool*c.cool[2], 0, 255);
        if (sample)
            sample[3] = r * 0.24 + g0 * 0.65 + b * 0.11;
        return "#" + (0x1000000 + (Math.round(r) << 16) + (Math.round(g0) << 8) + Math.round(b))
            .toString(16).slice(1);
    }

    // The gradient direction reproduces the luminance at the three vertices.
    // Preserve the intermediate hue except at a coincident stop.
    function facet(a, b, c) {
        let swap;
        if (b[3] < a[3]) { swap = a; a = b; b = swap; }
        if (c[3] < b[3]) { swap = c; c = b; b = swap; }
        if (b[3] < a[3]) { swap = a; a = b; b = swap; }
        const diff = c[3] - a[3];
        if (diff < 1)
            return b[4];
        const t = (b[3] - a[3]) / diff;
        const ux = c[0] - a[0], uy = c[1] - a[1];
        const x = b[1] - a[1] - t * uy;
        const y = t * ux - b[0] + a[0];
        const norm = x * x + y * y;
        const k = (x * ux + y * uy) / norm;
        if (!(k * k * norm > 0.01))
            return b[4];
        const brush = g.createLinearGradient(a[0], a[1], a[0] + x * k, a[1] + y * k);
        brush.addColorStop(0, a[4]);
        if (t > 0.02 && t < 0.98)
            brush.addColorStop(t, b[4]);
        brush.addColorStop(1, c[4]);
        return brush;
    }

    function triangle(a, b, c) {
        // Expand each edge by half a pixel. Keep acute joins short.
        const x = b[0] - a[0], y = b[1] - a[1];
        const s = c[0] - b[0], t = c[1] - b[1];
        const u = a[0] - c[0], v = a[1] - c[1];
        if (x * t - y * s < 0.04)
            return;
        const p = 1 / Math.sqrt(x * x + y * y);
        const q = 1 / Math.sqrt(s * s + t * t);
        const r = 1 / Math.sqrt(u * u + v * v);
        const i = 0.67 / Math.max(0.16, 1 + (u * x + v * y) * p * r);
        const j = 0.67 / Math.max(0.16, 1 + (x * s + y * t) * p * q);
        const k = 0.67 / Math.max(0.16, 1 + (s * u + t * v) * q * r);
        g.beginPath();
        g.moveTo(a[0] + (v * r + y * p) * i, a[1] - (u * r + x * p) * i);
        g.lineTo(b[0] + (y * p + t * q) * j, b[1] - (x * p + s * q) * j);
        g.lineTo(c[0] + (t * q + v * r) * k, c[1] - (s * q + u * r) * k);
        g.closePath();
        g.fillStyle = facet(a, b, c);
        g.fill();
    }

    function sculpture(z) {
        const center = rotated(camera.basis, -104, -13, z);
        const relief = camera.projection;
        // Optically centre the asymmetrical mark as it settles.
        center[1] += (options.kind === 0 ? 15 : options.kind === 1 ? 8 : 0) * (1 - relief);
        const p = project(center);
        const size = 34.5;
        // Converge to the analytic contour during the last few degrees,
        // so the finite-sided sweep never snaps to a different silhouette.
        const t = Math.min(1, relief / 0.09);
        return {
            center: center, screen: p, size: size, coverage: t * t * (3 - 2 * t),
            yaw: camera.angle + options.spin * rad * relief,
            pitch: camera.pitch - 0.22 * relief, roll: -0.16 * relief
        };
    }

    function drawSculpture(plan, layer) {
        const mark = plan.mark;
        const p = mark.screen;
        const alpha = g.globalAlpha;
        if (mark.coverage < 1) {
            g.globalAlpha = alpha * (1 - mark.coverage * mark.coverage);
            flatMark(p[0], p[1], mark.size * camera.scale / (1 - p[2] * camera.lens), options.kind);
        }
        if (mark.coverage > 0.0001 && layer !== "front") {
            g.globalAlpha = alpha * mark.coverage;
            if (typeof layer !== "function" || !layer(g, plan))
                drawVolume(mark, camera.projection);
        }
        g.globalAlpha = alpha;
        const ring = [];
        for (let i = 0; i < 24; ++i) {
            const a = i * tau / 24;
            ring.push([p[0] + Math.cos(a) * 123 * camera.scale, p[1] + Math.sin(a) * 123 * camera.scale]);
        }
        hits.push({id: 1, points: ring});
    }

    function drawVolume(mark, relief) {
        const center = mark.center, size = mark.size, angle = mark.yaw;
        const m = rotation(angle, mark.pitch, mark.roll);
        if (options.interactive) {
            const tiny = camera.scale * size < 13;
            if (!coarse || coarse.kind !== options.kind || coarse.tiny !== tiny)
                coarse = mesh(options.kind, true, tiny);
        } else if (!fine || fine.kind !== options.kind) {
            fine = mesh(options.kind, false, false);
        }
        const model = options.interactive ? coarse : fine;
        const relight = model.angle !== angle || model.pitch !== camera.pitch || model.colors !== colors || model.relief !== relief;
        model.relief = relief;
        model.angle = angle;
        model.pitch = camera.pitch;
        model.colors = colors;
        const points = model.projected;
        for (let i = 0; i < model.vertices.length; ++i) {
            const v = model.vertices[i];
            const p = points[i];
            const x = v[3] + (v[0] - v[3]) * relief;
            const y = v[4] + (v[1] - v[4]) * relief;
            const z = v[2] * relief;
            p[2] = center[2] + (m[6] * x + m[7] * y + m[8] * z) * size;
            const s = camera.scale / (1 - p[2] * camera.lens);
            p[0] = camera.cx + (center[0] + (m[0] * x + m[1] * y + m[2] * z) * size) * s;
            p[1] = camera.cy + (center[1] + (m[3] * x + m[4] * y + m[5] * z) * size) * s;
            if (!model.tiny && relight) {
                const n = model.normals[i];
                p[4] = illuminate(model.faces[i], rotated(m, n[0], n[1], n[2]), p[2] - center[2], p);
            }
        }
        const visible = model.visible;
        visible.length = 0;
        for (let i = 0; i < model.faces.length; ++i) {
            const f = model.faces[i];
            const a = points[f.a], b = points[f.b], c = points[f.c], d = points[f.d];
            // Keep a silhouette quad when either half faces the camera.
            if ((b[0] - a[0]) * (d[1] - a[1]) - (d[0] - a[0]) * (b[1] - a[1]) < 0
                    && (d[0] - c[0]) * (b[1] - c[1]) - (b[0] - c[0]) * (d[1] - c[1]) < 0) {
                if (relight)
                    f.light = "";
                continue;
            }
            f.depth = (a[2] + b[2] + c[2] + d[2]) / 4;
            if (model.tiny && (relight || !f.light))
                f.light = illuminate(f, rotated(m, f.n[0], f.n[1], f.n[2]), f.depth - center[2]);
            visible.push(f);
        }
        visible.sort((a, b) => a.depth - b.depth);
        // A subpixel overlap prevents hairline cracks in raster backends.
        g.lineWidth = 0.83;
        for (let i = 0; i < visible.length; ++i) {
            const f = visible[i];
            const a = points[f.a], b = points[f.b], c = points[f.c], d = points[f.d];
            if (!model.tiny) {
                triangle(a, b, d);
                triangle(b, c, d);
                continue;
            }
            g.beginPath();
            g.moveTo(a[0], a[1]);
            g.lineTo(b[0], b[1]);
            g.lineTo(c[0], c[1]);
            g.lineTo(d[0], d[1]);
            g.closePath();
            const brush = f.light;
            g.fillStyle = brush;
            g.fill();
            g.strokeStyle = brush;
            g.stroke();
        }
    }

    // Camera and composition
    function framing(w, h, box, swell) {
        let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
        for (const p of box) {
            minX = Math.min(minX, p[0]);
            maxX = Math.max(maxX, p[0]);
            minY = Math.min(minY, p[1]);
            maxY = Math.max(maxY, p[1]);
        }
        const scale = Math.min(w / (maxX - minX + swell), h / (maxY - minY + swell));
        return [-(minX + maxX) * 0.5 * scale, -(minY + maxY) * 0.5 * scale, scale];
    }

    // One camera solution per frame, including when Qt composites the
    // desk, the depth-tested surface and the controls in separate passes.
    function prepare(w, h, settings) {
        options = settings;
        if (previousColors !== options.colors) {
            cachedPalette = palette(options.colors);
            previousColors = options.colors;
        }
        colors = cachedPalette;
        const view = bound(settings.perspective, 0, 1);
        const depth = view * bound(settings.depth, 0, 1.5);
        const angle = settings.yaw * rad * view;
        const pitch = settings.pitch * rad * view;
        camera = {
            angle: angle, pitch: pitch, projection: view, lens: view / 1520,
            cx: 0, cy: 0, scale: 1,
            basis: rotation(angle, pitch, -0.052 * view)
        };
        const z = depth * 69;
        const center = point(-104, -13, z);
        const extent = 134 / (1 - center[2] * camera.lens);
        const bounds = [
            [[center[0] - extent, center[1] - extent], [center[0] + extent, center[1] + extent]],
            outline(134, -8, depth * 76, 184, 166, 0),
            outline(0, 128, depth * 53, 303, 64, 0)
        ];
        const all = outline(0, 0, 0, 556, 328, 26 * options.corner).concat(bounds[0], bounds[1], bounds[2]);
        const weights = [settings.objectFocus, settings.controlsFocus, settings.dockFocus];
        const sum = Math.max(1, weights[0] + weights[1] + weights[2]);
        const focus = bound(weights[0] + weights[1] + weights[2], 0, 1);
        const frame = framing(w, h, all, 38);
        const offset = [0, 0, 0];
        for (let i = 0; i < 3; ++i) {
            if (weights[i] <= 0)
                continue;
            const target = framing(w, h, bounds[i], [22, 46, 62][i]);
            for (let j = 0; j < 3; ++j)
                offset[j] += (target[j] - frame[j]) * weights[i] / sum;
        }
        camera.cx = (frame[0] + offset[0]) * settings.zoom + w / 2;
        camera.cy = (frame[1] + offset[1]) * settings.zoom + h / 2;
        camera.scale = (frame[2] + offset[2]) * settings.zoom;
        const opacity = bound(1 - focus + weights[0], 0, 1);
        return {
            w: w, h: h, options: settings, camera: camera, colors: colors,
            mark: opacity > 0.002 ? sculpture(z) : null, opacity: opacity,
            depth: depth, focus: focus, weights: weights
        };
    }

    function paintFrame(context, plan, layer) {
        const w = plan.w, h = plan.h, depth = plan.depth;
        const focus = plan.focus, weights = plan.weights;
        g = context;
        camera = plan.camera;
        colors = plan.colors;
        options = plan.options;
        const view = camera.projection;
        if (layer !== "back") {
            hits = [];
            hitLens = camera.lens;
        }
        g.save();
        g.lineCap = "round";
        g.lineJoin = "round";
        g.globalAlpha = 1;
        if (layer !== "front" && !options.transparent) {
            haze(w * 0.32, h * 0.41, w * 0.38, h * 0.64, colors.primary, 0.105);
            haze(w * 0.68, h * 0.56, w * 0.32, h * 0.6, colors.tertiary, 0.077);
            if (view > 0.01)
                haze(w / 2, h * (0.88 - 0.08 * focus), h * 0.76, h * 0.115, black, view * 0.43);
        }
        if (layer !== "front" && focus < 0.998) {
            g.globalAlpha = 1 - focus;
            desk(depth);
        }
        if (layer !== "back" && plan.mark) {
            g.globalAlpha = plan.opacity;
            drawSculpture(plan, layer);
        }
        if (layer !== "back" && focus - weights[1] < 0.998) {
            g.globalAlpha = bound(1 - focus + weights[1], 0, 1);
            controls(depth, weights[1]);
        }
        if (layer !== "back" && focus - weights[2] < 0.998) {
            g.globalAlpha = bound(1 - focus + weights[2], 0, 1);
            dock(depth, weights[2]);
        }
        g.restore();
        g = null;
        return hits;
    }

    function render(context, w, h, settings, accelerator) {
        return paintFrame(context, prepare(w, h, settings), accelerator);
    }

    function levelAt(id, x, y) {
        const meter = hits.find(row => row.id === id);
        if (!meter || !meter.start)
            return -1;
        const a = meter.start, b = meter.end;
        const dx = b[0] - a[0], dy = b[1] - a[1];
        const f = bound(((x - a[0]) * dx + (y - a[1]) * dy) / Math.max(1, dx * dx + dy * dy), 0, 1);
        // Undo the perspective divide so the handle stays under the pointer.
        const d0 = 1 - a[2] * hitLens, d1 = 1 - b[2] * hitLens;
        return f * d0 / ((1 - f) * d1 + f * d0);
    }

    return {render: render, prepare: prepare, paintFrame: paintFrame, hitTest: hitTest, levelAt: levelAt};
}
