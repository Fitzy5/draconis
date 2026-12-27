"""The people themselves: what each one wears and holds. To change someone, change their function and run make.py."""
import math

from mathutils import Matrix, Vector

from kit import X, Y, Z, Body

SIDES = (("l", 1), ("r", -1))


class Person(Body):
    """A body with the clothes that several people share. Heights come from the joints, so they hold for other proportions."""

    def __init__(self, joints):
        super().__init__(joints)
        at = self.at
        self.hip, self.knee, self.ankle = at["upperleg.l"].z, at["lowerleg.l"].z, at["foot.l"].z
        self.waist, self.chest = at["spine"].z + 0.06, at["chest"].z
        self.shoulder, self.neck = at["upperarm.l"].z, at["head"].z
        self.reach = at["upperarm.l"].x
        self.follow_head = self.bone("head")

    # --- body ---

    def legs(self, cloth, boot, cuff=None, boot_top=0.55, wide=1.0):
        shin = self.knee - self.ankle
        for side, sign in SIDES:
            x = self.at[f"upperleg.{side}"].x * 1.06
            w = self.leg(side)
            top = self.ankle + shin * boot_top
            heel, toes = self.at[f"foot.{side}"].y, self.at[f"toes.{side}"].y

            def ring(z, r, y=0.0):
                return ((x, y, z), r * wide, r * wide * 1.08)
            self.loft([ring(self.hip + 0.08, 0.085), ring(self.hip - 0.08, 0.108), ring(self.hip - 0.3, 0.094),
                       ring(self.knee + 0.07, 0.074), ring(self.knee - 0.02, 0.074, -0.008), ring(self.knee - 0.12, 0.07, 0.006),
                       ring(top - 0.05, 0.07, 0.01)], cloth, w, sides=8)
            self.loft([ring(top + 0.012, 0.09, 0.01), ring(top - 0.055, 0.088, 0.01), ring(top - 0.06, 0.078, 0.014),
                       ring(self.ankle + 0.1, 0.06, heel - 0.03), ring(self.ankle, 0.062, heel - 0.012), ring(0.0, 0.064, heel - 0.012)], boot, w,
                      sides=8, bands=[cuff or boot, cuff or boot, None, None, None, None])
            foot = [((x, heel, 0.06), 0.05, 0.055), ((x, heel - 0.05, 0.068), 0.062, 0.068), ((x, toes, 0.055), 0.066, 0.055),
                    ((x, toes - 0.1, 0.045), 0.068, 0.045), ((x, toes - 0.17, 0.03), 0.045, 0.03)]
            self.loft(foot, boot, self.foot(side), sides=8, v=Z)

    def trunk(self, cloth, chest=1.0, bands=None, belly=1.0):
        """From the hips to the neck. `bands`: a function (ring, angle)."""
        s, n = self.shoulder, self.neck
        self.loft([((0, 0, self.hip - 0.04), 0.13, 0.09), ((0, 0, self.hip + 0.08), 0.178, 0.122),
                   ((0, 0, self.waist), 0.148 * belly, 0.108 * belly), ((0, -0.005, self.waist + 0.17), 0.165 * belly, 0.118 * belly),
                   ((0, -0.012, self.chest + 0.02), 0.208 * chest, 0.14 * chest), ((0, 0, s - 0.03), 0.226 * chest, 0.132 * chest),
                   ((0, 0.005, s + 0.055), 0.165, 0.105), ((0, 0, s + 0.1), 0.085, 0.08), ((0, 0, n + 0.03), 0.06, 0.064)],
                  cloth, self.torso, sides=12, bands=bands)

    def skirt(self, cloth, bottom, flare=0.25, wave=0.05, trim=None, slit=None, hold=0.35, thin=0.7, full=0.085):
        """Below the belt, down to the height `bottom`. `slit`: the color of a stripe down the front. `full`: how
        far it stands off the hips; less than usual under a tabard."""
        top = self.waist + 0.02
        rows, count = [], 6
        for t in [i / count for i in range(count)] + [1 - min(0.12, 0.05 / (top - bottom)), 1]:
            z = top + (bottom - top) * t
            wide = 0.155 + full * min(1, (top - z) / 0.2) + flare * t  # round the hips and thighs
            rows.append(((0, 0.0, z), wide, wide * thin, {"wave": (wave * t, 6)}))
        rows.append(((0, 0, bottom + 0.012), rows[-1][1] * 0.86, rows[-1][2] * 0.86))

        def band(ring, angle):
            if trim and ring >= count:
                return trim
            if slit and (angle < 13 or angle > 347):
                return slit
            return cloth
        self.loft(rows, cloth, self.skirt_weights(hold), sides=18, bands=band)

    def skirt_weights(self, hold):
        return Body.skirt(self, hold)

    def belt(self, leather="leather", buckle="gold", high=0.075):
        z = self.waist
        self.loft([((0, 0, z - high / 2), 0.176, 0.13), ((0, 0, z + high / 2), 0.17, 0.126)], f"{leather}:leather", self.torso, sides=12)
        self.box((0, -0.135, z), (0.075, 0.03, high * 1.15), f"{buckle}:metal", self.torso)

    def pouch(self, x, color="leather", size=0.1):
        """On the belt, on the side of the sign of `x`."""
        x = math.copysign(0.125, x)
        self.box((x, -0.135, self.waist - 0.075), (size, 0.07, size * 1.15), f"{color}*0.9:leather", self.torso, taper=(0.8, 0.8))

    def arms(self, sleeve, glove, cuff=None, wide=1.0, bracer=None):
        for side, sign in SIDES:
            at, w = self.at, self.arm(side)
            z = self.shoulder
            elbow, wrist, hand = (at[f"{b}.{side}"].x * sign for b in ("lowerarm", "wrist", "hand"))

            def ring(x, r, deep=1.0):
                return ((x * sign, 0, z), r, r * deep)
            self.loft([ring(self.reach - 0.06, 0.075), ring(self.reach + 0.02, 0.088), ring(self.reach + 0.14, 0.076), ring(elbow - 0.06, 0.062),
                       ring(elbow, 0.06), ring(elbow + 0.07, 0.062), ring(wrist - 0.12, 0.054 * wide), ring(wrist, 0.05 * wide)],
                      sleeve, w, sides=8, u=Z)
            if bracer:
                self.loft([ring(elbow + 0.1, 0.07), ring(elbow + 0.13, 0.076), ring(wrist - 0.03, 0.062), ring(wrist, 0.068)], bracer, w, sides=8, u=Z)
            elif cuff:
                self.loft([ring(wrist - 0.075, 0.058 * wide), ring(wrist - 0.07, 0.066 * wide), ring(wrist + 0.005, 0.07 * wide)], cuff, w, sides=8, u=Z)
            # A closed fist round the grip, with the thumb in front
            grip = at[f"handslot.{side}"]
            self.loft([ring(wrist - 0.02, 0.043), ring(hand, 0.046)], glove, w, sides=8, u=Z)
            follow = self.bone(f"hand.{side}")
            c = grip.x * sign
            self.loft([((c * sign - 0.075 * sign, 0, z - 0.008), 0.05, 0.05), ((c * sign - 0.03 * sign, 0, z - 0.014), 0.064, 0.06, {"p": 3}),
                       ((c * sign + 0.03 * sign, 0, z - 0.022), 0.062, 0.058, {"p": 3}), ((c * sign + 0.052 * sign, 0, z - 0.03), 0.04, 0.045)],
                      glove, follow, sides=8, u=Z)
            self.box((c * sign - 0.02 * sign, -0.058, z - 0.045), (0.065, 0.035, 0.035), glove, follow)

    def shoulders(self, color, rim=None, size=1.0, plates=2):
        for side, sign in SIDES:
            w = self.arm(side)
            follow = lambda p, w=w, side=side: {f"upperarm.{side}": 0.75, "chest": 0.25}
            for i in range(plates):
                x, r = self.reach + 0.005 + 0.075 * i, (0.128 - 0.018 * i) * size
                self.loft([((sign * (x - 0.075), 0, self.shoulder + 0.012), r * 0.62, r * 0.72), ((sign * (x - 0.03), 0, self.shoulder + 0.012), r * 0.95, r),
                           ((sign * (x + 0.045), 0, self.shoulder + 0.005), r, r * 1.02), ((sign * (x + 0.062), 0, self.shoulder + 0.005), r * 1.04, r * 1.06),
                           ((sign * (x + 0.064), 0, self.shoulder), r * 0.6, r * 0.6)], color, follow, sides=10, u=Z,
                          bands=[None, None, rim, rim, None])

    # --- head ---

    def head(self, skin="skin", brow="bark", eyes=True, jaw=1.0, frown=0.12, age=False):
        n, w = self.neck, self.follow_head
        self.loft([((0, -0.035, n - 0.01), 0.05, 0.06), ((0, -0.03, n + 0.04), 0.092 * jaw, 0.112), ((0, -0.014, n + 0.12), 0.125 * jaw, 0.143),
                   ((0, 0, n + 0.22), 0.142, 0.162), ((0, 0.006, n + 0.32), 0.144, 0.166), ((0, 0.012, n + 0.41), 0.115, 0.135),
                   ((0, 0.015, n + 0.46), 0.05, 0.06)], f"{skin}:skin", w, sides=12)
        self.box((0, -0.168, n + 0.165), (0.044, 0.06, 0.09), f"{skin}*1.04:skin", w, taper=(0.55, 0.35))
        self.box((0, -0.148, n + 0.075), (0.066, 0.02, 0.014), f"{skin}*0.62:skin", w)
        for sign in (1, -1):
            self.ball((sign * 0.142, 0.012, n + 0.18), (0.02, 0.036, 0.048), f"{skin}*0.95:skin", w, sides=6, rings=4)
            if eyes:
                self.box((sign * 0.058, -0.15, n + 0.212), (0.05, 0.022, 0.036), "bone", w)
                self.box((sign * 0.056, -0.157, n + 0.21), (0.027, 0.02, 0.038), "cloth_dark*0.45", w)
                tilt = Matrix.Translation((sign * 0.06, -0.155, n + 0.262)) @ Matrix.Rotation(-sign * frown, 4, "Y")
                self.box((0, 0, 0), (0.072, 0.03, 0.02), f"{brow}:hair", w, frame=tilt)

    def hair(self, color, length=0.0, wide=1.0, fringe=True):
        """A cap of hair, open at the face; `length` is how far it falls below the chin."""
        n, w = self.neck, self.head_and_back()
        bottom = n + 0.12 - length
        rows = [((0, 0.03, bottom), 0.14 * wide, 0.13, {"arc": (75, 285)}), ((0, 0.02, n + 0.12), 0.158 * wide, 0.165, {"arc": (72, 288)}),
                ((0, 0.01, n + 0.24), 0.166, 0.182, {"arc": (58, 302)}), ((0, 0.01, n + 0.325), 0.164, 0.186, {"arc": (34, 326)}),
                ((0, 0.012, n + 0.38), 0.155, 0.176, {"arc": (0, 360)}), ((0, 0.016, n + 0.455), 0.11, 0.125, {"arc": (0, 360)}),
                ((0, 0.02, n + 0.49), 0.03, 0.035, {"arc": (0, 360)})]
        if not fringe:  # under a hat, which it would stick out of
            rows = rows[:3]
        self.loft(rows, f"{color}:hair", w, sides=16, thick=0.024)
        if fringe:
            for x, turn, long in ((-0.095, 0.5, 0.11), (-0.03, 0.22, 0.1), (0.05, -0.3, 0.085), (0.11, -0.55, 0.12)):
                lock = Matrix.Translation((x, -0.16 + abs(x) * 0.35, n + 0.365)) @ Matrix.Rotation(turn, 4, "Y") @ Matrix.Rotation(0.12, 4, "X")
                self.box((0, 0, -long / 2 + 0.03), (0.075, 0.036, long), f"{color}*1.08:hair", w, frame=lock @ Matrix.Rotation(math.pi, 4, "Y") @ Matrix.Translation((0, 0, long - 0.06)), taper=(0.35, 0.6))

    def head_and_back(self):
        def weigh(p):
            low = min(1.0, max(0.0, (self.neck + 0.06 - p.z) / 0.2)) * 0.7
            return {"head": 1 - low, "chest": low}
        return weigh

    def beard(self, color, long=0.1, wide=1.0, moustache=True):
        n, w = self.neck, self.follow_head
        self.loft([((0, -0.075, n - long), 0.03, 0.03), ((0, -0.075, n - long * 0.45), 0.075 * wide, 0.062), ((0, -0.055, n + 0.02), 0.105 * wide, 0.106),
                   ((0, -0.03, n + 0.1), 0.133 * wide, 0.13, {"arc": (0, 360)}), ((0, -0.01, n + 0.16), 0.142 * wide, 0.12)][:3]
                  + [((0, -0.03, n + 0.075), 0.128 * wide, 0.132)], f"{color}:hair", w, sides=10)
        for sign in (1, -1):
            self.box((sign * 0.122 * wide, -0.04, n + 0.14), (0.035, 0.09, 0.15), f"{color}:hair", w, taper=(0.7, 0.8))
            if moustache:
                tilt = Matrix.Translation((sign * 0.036, -0.162, n + 0.102)) @ Matrix.Rotation(sign * 0.35, 4, "Y")
                self.box((0, 0, 0), (0.08, 0.035, 0.03), f"{color}*1.1:hair", w, frame=tilt)

    def wizard_hat(self, color, band, brim=0.33, tall=1.0, bend=1):
        n, w = self.neck + 0.29, self.follow_head
        tip = [((0, 0.01, n), brim, brim * 0.98, {"wave": (0.05, 3)}), ((0, 0.01, n + 0.022), brim * 1.0, brim * 0.98, {"wave": (0.05, 3)}),
               ((0, 0.01, n + 0.05), 0.185, 0.2), ((0, 0.01, n + 0.055), 0.176, 0.19), ((0, 0.01, n + 0.12), 0.166, 0.178),
               ((0.0, 0.015, n + 0.125), 0.158, 0.17), ((0.005 * bend, 0.03, n + 0.12 + 0.13 * tall), 0.118, 0.125),
               ((0.02 * bend, 0.055, n + 0.12 + 0.26 * tall), 0.078, 0.08), ((0.06 * bend, 0.085, n + 0.12 + 0.35 * tall), 0.05, 0.05),
               ((0.13 * bend, 0.1, n + 0.12 + 0.385 * tall), 0.032, 0.03), ((0.2 * bend, 0.1, n + 0.12 + 0.36 * tall), 0.008, 0.008)]
        c = f"{color}:cloth"
        self.loft([((0, 0.01, n + 0.03), 0.15, 0.16)] + tip, c, w, sides=14, bands=[f"{color}*0.7:cloth", f"{color}*1.15:cloth", c, band, band, band] + [c] * 8)

    def hood(self, color, mantle=True, peak=1.0, open_at=48, rim=None):
        n, w = self.neck, self.head_and_back()
        c = f"{color}:cloth"
        o = open_at

        def row(z, wide, deep, y, a):
            return ((0, y, z), wide, deep, {"arc": (a, 360 - a)})
        self.loft([row(n - 0.02, 0.135, 0.14, 0.0, o * 0.55), row(n + 0.07, 0.168, 0.182, 0.005, o * 0.9), row(n + 0.2, 0.19, 0.212, 0.01, o),
                   row(n + 0.32, 0.186, 0.216, 0.012, o * 0.92), row(n + 0.42, 0.15, 0.19, 0.03, o * 0.6), row(n + 0.49, 0.092, 0.13, 0.06, o * 0.2),
                   row(n + 0.525 + 0.02 * peak, 0.03, 0.05, 0.1 + 0.04 * peak, 0)], c, w, sides=16, thick=0.03,
                  bands=(lambda ring, angle: rim if rim and ring < 5 and min(angle, 360 - angle) < o + 14 else c))
        if mantle:
            s = self.shoulder
            self.loft([((0, 0.005, s - 0.13), 0.33, 0.215, {"wave": (0.04, 7)}), ((0, 0.005, s - 0.02), 0.3, 0.19), ((0, 0.005, s + 0.075), 0.2, 0.15),
                       ((0, 0.0, n + 0.03), 0.128, 0.132), ((0, 0, n + 0.05), 0.09, 0.09)], c, self.mantle_weights, sides=16)

    def mantle_weights(self, p):
        out = {"chest": 1.0}
        side = "l" if p.x > 0 else "r"
        pull = max(0.0, min(1.0, (abs(p.x) - self.reach + 0.02) / 0.14)) * 0.55
        return {"chest": 1 - pull, f"upperarm.{side}": pull} if pull else out

    def scarf(self, color, knot=True):
        s = self.shoulder
        self.loft([((0, 0, s + 0.02), 0.175, 0.15), ((0, -0.005, s + 0.07), 0.17, 0.155), ((0, -0.005, self.neck + 0.0), 0.128, 0.132),
                   ((0, 0, self.neck + 0.035), 0.1, 0.1)], f"{color}:cloth", self.bone("chest"), sides=12)
        if knot:
            self.box((0.06, -0.165, s - 0.04), (0.08, 0.03, 0.22), f"{color}*0.92:cloth", self.bone("chest"), taper=(0.6, 1))

    def cape(self, color, bottom, wide=0.3, clasp=None, trim=None, lining=None, spread=82):
        s, count = self.shoulder, 7
        top = s + 0.07
        rows = []
        for t in [i / count for i in range(count)] + [1 - 0.05 / (top - bottom), 1]:
            z = top + (bottom - top) * t
            w = 0.2 + (wide - 0.2) * min(1, t * 2.2) + 0.08 * t
            d = 0.125 + 0.05 * min(1, t * 4) + 0.1 * t
            edge = 180 - spread + 18 * t
            rows.append(((0, 0.015, z), w, d, {"arc": (edge, 360 - edge), "wave": (0.07 * t, 9)}))
        c = f"{color}:cloth"
        self.loft(rows, c, self.cape_weights, sides=14, thick=0.022, bands=lambda ring, angle: trim if trim and ring >= count else c)
        if clasp:
            for sign in (1, -1):
                self.ball((sign * 0.15, -0.105, s + 0.035), (0.034, 0.022, 0.034), clasp, self.bone("chest"), sides=6, rings=4)

    def cape_weights(self, p):
        out = Body.skirt(self, 0.62)(p) if p.z < self.waist else self.torso(p)
        return out

    # --- things on the body ---

    def tabard(self, color, bottom, emblem=None, trim=None):
        """A strip of cloth over the chest that falls below the belt."""
        c = f"{color}:cloth"
        for low, high, deep in ((self.waist, self.shoulder - 0.0, 1), (bottom, self.waist + 0.01, 0)):
            rows = []
            for i in range(5):
                t = i / 4
                z = low + (high - low) * t
                if deep:
                    y = -0.128 - 0.034 * math.sin(math.pi * min(1, t * 1.15))
                else:
                    y = -0.15 - 0.055 * (1 - t)
                rows.append(((0, y, z), 0.112 + (0.0 if deep else 0.03 * (1 - t)), 0.014, {"p": 5}))
            self.loft(rows, c, self.torso if deep else self.skirt_weights(0.45), sides=8, bands=[trim if trim and not deep else c, c, c, c, c])
        if emblem:
            emblem()

    def quiver(self, color, feathers):
        lean = Matrix.Translation((-0.06, 0.2, self.chest + 0.02)) @ Matrix.Rotation(-0.42, 4, "Y")
        chest = self.bone("chest")
        self.loft([((0, 0, -0.32), 0.05, 0.045), ((0, 0, 0.2), 0.072, 0.06), ((0, 0, 0.21), 0.08, 0.068), ((0, 0, 0.26), 0.08, 0.068)],
                  f"{color}:leather", chest, sides=8, frame=lean, bands=[None, None, f"{color}*1.4:leather", f"{color}*1.4:leather"])
        for x, y, up in ((-0.03, -0.02, 0.0), (0.03, 0.015, 0.05), (0.0, 0.03, 0.02), (0.035, -0.03, -0.02)):
            self.box((x, y, 0.33 + up), (0.012, 0.012, 0.2), "wood:wood", chest, frame=lean)
            self.box((x, y, 0.4 + up), (0.05, 0.01, 0.1), feathers, chest, frame=lean, taper=(0.6, 1))
            self.box((x, y, 0.4 + up), (0.01, 0.05, 0.1), feathers, chest, frame=lean, taper=(1, 0.6))
        # The strap over the chest
        strap = Matrix.Translation((0, 0.0, self.chest + 0.02)) @ Matrix.Rotation(0.78, 4, "Y")
        self.loft([((0, 0, -0.022), 0.245, 0.158), ((0, 0, 0.022), 0.245, 0.158)], f"{color}*1.2:leather", self.torso, sides=14, frame=strap)

    def lantern(self, x):
        """The sign of the Lantern Company, lit, on the belt."""
        c = Vector((x, -0.1, self.waist - 0.17))
        w = self.bone("hips")
        self.box(c, (0.07, 0.07, 0.1), "@fire", w)
        for dz in (-0.058, 0.058):
            self.box(c + Z * dz, (0.105, 0.105, 0.022), "steel_dark:metal", w)
        for dx in (-1, 1):
            for dy in (-1, 1):
                self.box(c + Vector((dx * 0.041, dy * 0.041, 0)), (0.016, 0.016, 0.11), "steel_dark:metal", w)
        self.box(c + Z * 0.085, (0.06, 0.06, 0.05), "steel_dark:metal", w, taper=(0.3, 0.3))
        self.box(c + Z * 0.13, (0.016, 0.016, 0.08), "leather:leather", w)

    # --- things in the hands; x is the width of a blade, y runs along it, z is its flat ---

    def slot(self, side):
        # a wizard's thumb and a knight's knuckles agree on the pack's own hand bone
        return self.joints[f"handslot.{side}"].copy(), self.bone(f"hand.{side}")

    def along(self, rows, material, frame, w, sides=8, bands=None):
        """A loft along y of the hand's frame. A row: (y, width, thickness) and optionally (x, z)."""
        rings = [(Vector((r[3] if len(r) > 3 else 0, r[0], r[4] if len(r) > 4 else 0)), r[1], r[2]) for r in rows]
        self.loft(rings, material, w, sides=sides, u=X, v=Z, frame=frame, bands=bands)

    def sword(self, side="r", blade="bone:metal", hilt="steel_dark:metal", grip="leather:leather", long=1.2, wide=0.062, gem=None):
        m, w = self.slot(side)
        self.along([(0.13, wide, 0.02), (0.13 + long * 0.55, wide * 0.9, 0.018), (0.13 + long * 0.88, wide * 0.72, 0.014), (0.13 + long, 0.004, 0.004)], blade, m, w, sides=4)
        self.along([(-0.13, 0.026, 0.026), (0.1, 0.022, 0.022)], grip, m, w, sides=6)
        for sign in (1, -1):
            self.box((sign * 0.075, 0.105, 0), (0.15, 0.045, 0.045), hilt, w, frame=m)
            self.box((sign * 0.15, 0.115, 0), (0.035, 0.07, 0.05), hilt, w, frame=m)
        self.ball((0, -0.155, 0), (0.042, 0.042, 0.036), gem or hilt, w, sides=6, rings=4, frame=m)

    def dagger(self, side, blade="bone:metal", hilt="gold:metal", long=0.52):
        m, w = self.slot(side)
        self.along([(0.09, 0.05, 0.016), (0.09 + long * 0.45, 0.054, 0.016, 0.012), (0.09 + long * 0.8, 0.034, 0.012, 0.0), (0.09 + long, 0.004, 0.004, -0.03)], blade, m, w, sides=4)
        self.along([(-0.1, 0.024, 0.024), (0.07, 0.022, 0.022)], "leather*0.8:leather", m, w, sides=6)
        self.box((0, 0.075, 0), (0.16, 0.035, 0.045), hilt, w, frame=m)
        self.ball((0, -0.115, 0), (0.032, 0.03, 0.03), hilt, w, sides=6, rings=4, frame=m)

    def staff(self, glow, wood="wood:wood", claw="gold:metal", side="r", long=1.55, size=0.1):
        m, w = self.slot(side)
        self.along([(-1.0, 0.018, 0.018), (-0.95, 0.03, 0.03), (-0.4, 0.03, 0.03, 0.012), (0.2, 0.028, 0.028, -0.006), (0.8, 0.032, 0.032, 0.012),
                    (long - 0.42, 0.036, 0.036), (long - 0.3, 0.046, 0.046)], wood, m, w, sides=6)
        self.along([(long - 0.36, 0.05, 0.05), (long - 0.31, 0.06, 0.06), (long - 0.27, 0.045, 0.045)], claw, m, w, sides=8)
        for i in range(3):  # three horns hold the light
            turn = m @ Matrix.Rotation(i * math.tau / 3 + 0.3, 4, "Y")
            self.along([(long - 0.3, 0.026, 0.024, 0.03), (long - 0.2, 0.026, 0.024, 0.105), (long - 0.08, 0.022, 0.02, 0.13), (long + 0.05, 0.004, 0.004, 0.085)],
                       wood, turn, w, sides=5)
        self.ball((0, long - 0.11, 0), (size, size * 1.1, size), f"@{glow}", w, sides=8, rings=6, frame=m)

    def bow(self, wood="wood:wood", tips="bone", string="bone", glow=None):
        m, w = self.slot("l")
        # In the pack's bow clips the arrow leaves along -x of the hand, and the bow stands along z.
        rows = []
        for i in range(-6, 7):
            t = i / 6
            x = 0.0 - 0.02 + 0.34 * abs(t) ** 1.7 - (0.13 * max(0.0, abs(t) - 0.8) / 0.2)
            thick = 0.036 - 0.02 * abs(t)
            rows.append((Vector((x, 0, t * 0.92)), thick, thick * 0.8))
        end = 0.17
        bands = [tips if i in (0, 11) else ("leather:leather" if i in (5, 6) else wood) for i in range(12)]
        self.loft(rows, wood, w, sides=6, u=X, v=Y, frame=m, bands=bands)
        self.loft([(Vector((end, 0, -0.86)), 0.007, 0.007), (Vector((end, 0, 0.86)), 0.007, 0.007)], glow or string, w, sides=4, v=Y, frame=m)

    def shield(self, face, rim, shape="kite", emblem=None, side="l"):
        m, w = self.slot(side)
        # The hand's z points away from the back of the hand; x of the left hand points to the wearer's right.
        outline = {"kite": [(-0.26, 0.3), (-0.14, 0.4), (0, 0.43), (0.14, 0.4), (0.26, 0.3), (0.27, 0.05), (0.18, -0.3), (0, -0.62), (-0.18, -0.3), (-0.27, 0.05)],
                   "round": [(0.31 * math.sin(a), 0.31 * math.cos(a)) for a in [math.tau * i / 12 for i in range(12)]]}[shape]
        front = m @ Matrix.Translation((0, 0.02, 0.085)) @ Matrix.Rotation(math.pi / 2, 4, "Z")
        self.plate(outline, 0.035, face, w, front, bulge=0.05, rim=rim)
        self.box((0, 0, 0.05), (0.05, 0.3, 0.03), "leather:leather", w, frame=m)
        if emblem:
            emblem(front @ Matrix.Translation((0, 0, 0.066)), w)


def _rough(points, size):
    return [(x * size, y * size) for x, y in points]


def _dragon(p, centre, size, w, color="gold:metal"):
    """The crest of House Draconis: a dragon with raised wings. `centre`: a frame whose z looks at the viewer, or a point on
    the front of the body."""
    frame = centre if isinstance(centre, Matrix) else Matrix.Translation(centre) @ Matrix.Rotation(math.pi / 2, 4, "X")
    for sign in (1, -1):
        wing = [(0.06, 0.0), (0.2, 0.32), (0.34, 0.62), (0.52, 0.42), (0.58, 0.12), (0.42, 0.14), (0.36, -0.06), (0.24, 0.02), (0.18, -0.14)]
        p.plate([(sign * x * size, y * size) for x, y in wing], 0.018, color, w, frame)
    body = [(-0.05, 0.5), (-0.17, 0.42), (-0.08, 0.36), (-0.09, 0.05), (-0.06, -0.3), (0.12, -0.56), (0.05, -0.28), (0.1, 0.05), (0.06, 0.4), (0.04, 0.5)]
    p.plate(_rough(body, size), 0.03, color, w, frame)


# --- Jan, Leo and the heroes -------------------------------------------------------------------------------------------

def jan(p):
    """Sergeant of the Lantern Company, as a Knight: an old kettle hat, a beard, a padded coat under the Company's blue."""
    _jan_coat(p, "steel_dark*1.05:mail", "steel_dark:mail", "steel_dark*0.8:mail", "player*0.85")
    p.shoulders("steel*0.85:metal", "steel*1.05:metal", size=0.98)
    p.scarf("player*0.7", knot=False)
    n, w = p.neck, p.follow_head
    p.loft([((0, 0.01, n + 0.27), 0.155, 0.17), ((0, 0.005, n + 0.262), 0.29, 0.3), ((0, 0.005, n + 0.28), 0.292, 0.302), ((0, 0.01, n + 0.33), 0.186, 0.204),
            ((0, 0.01, n + 0.36), 0.18, 0.198), ((0, 0.01, n + 0.44), 0.158, 0.176), ((0, 0.01, n + 0.505), 0.098, 0.115), ((0, 0.01, n + 0.53), 0.02, 0.03)],
           "steel_dark*1.15:metal", w, sides=14, bands=["steel_dark*0.7:metal", "steel:metal", "steel*0.95:metal", "steel_dark*0.8:metal", None, None, None, None])
    p.sword(blade="steel*1.15:metal", hilt="steel_dark:metal")
    p.shield("player*0.75:cloth", "steel:metal", "kite", lambda m, w: p.plate(
        _rough([(-0.4, -0.7), (0.4, -0.7), (0.4, 0.35), (0, 0.85), (-0.4, 0.35)], 0.13), 0.02, "gold:metal", w, m, bulge=0.02))


def _jan_coat(p, trunk, skirt, trim, cape, bottom=0.0):
    """What Jan wears in every class: the Company's blue with its flame, the lantern, and the beard. `bottom`: how much
    longer than a soldier's the coat is."""
    p.legs("leather*0.9:cloth", "leather*0.75:leather", "leather:leather", boot_top=0.8)
    p.trunk(trunk, chest=1.06, belly=1.08)
    p.skirt(skirt, p.hip - 0.22 - bottom, flare=0.05, wave=0.02, full=0.05, trim=trim)
    p.arms("cloth_pale*0.92:cloth", "leather*0.85:leather", bracer="leather:leather")

    def flame():
        chest, z = p.bone("chest"), p.chest + 0.05
        p.plate([(0.045, -0.07), (0.045, 0.04), (0, 0.095), (-0.045, 0.04), (-0.045, -0.07)], 0.014, "gold:metal", chest,
                Matrix.Translation((0, -0.176, z)) @ Matrix.Rotation(math.pi / 2, 4, "X"), rim="gold*0.8:metal")
    p.tabard("player*0.8", p.hip - 0.3, flame, trim="gold*0.85:cloth")
    p.belt()
    p.pouch(-0.16)
    p.lantern(0.18)
    p.cape(cape, p.hip - 0.15, wide=0.27, clasp="gold:metal", trim="player*0.62:cloth")
    p.head(brow="bark*0.9", jaw=1.06, frown=0.06)
    p.hair("bark*1.05", length=0.1, fringe=False)
    p.beard("bark*1.1", long=0.09)


def jan_wizard(p):
    _jan_coat(p, "water*1.1:cloth", "water*1.1:cloth", "gold*0.85:cloth", "player*0.85", bottom=0.12)
    p.scarf("player*0.7", knot=False)
    p.wizard_hat("player*0.8", "gold:metal", brim=0.34)
    p.staff("magic_lightning")


def jan_cleric(p):
    _jan_coat(p, "cloth_pale:cloth", "cloth_pale:cloth", "gold*0.85:cloth", "cloth_pale*0.95", bottom=0.12)
    p.hood("cloth_pale", open_at=54, rim="gold*0.85:cloth")
    p.staff("magic_heal")


def jan_rogue(p):
    _jan_coat(p, "stone_dark*1.1:cloth", "stone_dark:cloth", "stone_dark*0.75:cloth", "stone_dark")
    p.hood("steel_dark*0.95", peak=1.4, open_at=54, rim="player*0.8:cloth")
    p.dagger("r", "steel*1.15:metal")
    p.dagger("l", "steel*1.15:metal")


def jan_ranger(p):
    _jan_coat(p, "leather*1.1:leather", "leather:leather", "leather*0.8:leather", "leaf_forest*0.85")
    p.quiver("leather", "bone:cloth")
    p.hood("leaf_forest*0.9", mantle=False, open_at=54, rim="leaf_fields*0.9:cloth")
    p.scarf("leaf_forest*0.8", knot=False)
    p.bow()


def leo(p):
    """Leo Draconis, who calls himself Leo Miller: a miller's son's clothes, and a sword that is much too good."""
    p.legs("stone_dark*1.1:cloth", "leather*0.9:leather", "leather*1.2:leather", boot_top=0.72)
    p.trunk("cloth_pale*0.95:cloth", chest=0.98)
    s = p.shoulder
    p.loft([((0, 0, p.waist - 0.02), 0.168, 0.126), ((0, -0.004, p.waist + 0.17), 0.178, 0.13), ((0, -0.012, p.chest + 0.02), 0.219, 0.151),
            ((0, 0, s - 0.03), 0.212, 0.143), ((0, 0.003, s + 0.045), 0.165, 0.118)], "leather*1.25:leather", p.torso, sides=12,
           bands=lambda ring, angle: "cloth_pale:cloth" if angle < 20 or angle > 340 else None)
    p.skirt("leather*1.25:leather", p.hip - 0.2, flare=0.06, wave=0.02, trim="leather*0.95:leather", slit="stone_dark:cloth")
    p.arms("cloth_pale*0.95:cloth", "skin:skin", bracer="leather*0.95:leather")
    p.belt("leather*0.7", "gold")
    p.pouch(0.15)
    p.cape("water*1.25", p.knee + 0.05, wide=0.27, clasp="gold:metal", trim="water*0.9:cloth")
    p.scarf("water*1.25", knot=False)
    p.ball((0, -0.16, s + 0.03), (0.036, 0.02, 0.042), "gold:metal", p.bone("chest"), sides=6, rings=4)
    p.head(brow="brick*0.75", jaw=0.95, frown=-0.04)
    p.hair("brick*0.95", length=0.05)
    p.sword(blade="steel*1.35:metal", hilt="gold:metal", grip="ember*0.7:leather", long=1.28, gem="@glow_eyes")


def odell(p):
    """The Company's healer: pale robes, a wide hat, a green light."""
    p.legs("cloth_pale*0.7:cloth", "leather:leather")
    p.trunk("cloth_pale:cloth")
    p.skirt("cloth_pale:cloth", 0.2, flare=0.17, trim="gold*0.85:cloth", slit="leaf_forest*1.15:cloth", hold=0.3)
    p.arms("cloth_pale*0.97:cloth", "skin:skin", cuff="gold*0.85:cloth", wide=1.5)
    p.belt("leather", "gold")
    s = p.shoulder
    p.loft([((0, 0.003, s - 0.1), 0.29, 0.185), ((0, 0.003, s - 0.07), 0.288, 0.184), ((0, 0.003, s + 0.06), 0.19, 0.138), ((0, 0, p.neck + 0.02), 0.09, 0.094)],
           "cloth_pale*1.08:cloth", p.mantle_weights, sides=16, bands=["gold*0.9:cloth", None, None, None])
    for sign in (1, -1):  # the stole of a priest
        p.box((sign * 0.075, -0.15, p.chest - 0.1), (0.052, 0.05, 0.54), "leaf_forest*1.2:cloth", p.torso)
    p.head(brow="stone_pale", frown=-0.16)
    p.hair("stone_pale*0.95", length=0.02, fringe=False)
    p.beard("stone_pale", long=0.16, wide=0.95)
    p.wizard_hat("cloth_pale", "gold:metal", brim=0.36)
    p.staff("magic_heal")


def bastian(p):
    """Leo's uncle, a knight by the book: full plate, a closed helm, the dragon on his shield."""
    plate = "steel:metal"
    p.legs("steel_dark:mail", plate, "gold*0.95:metal", boot_top=0.92, wide=1.06)
    for side, _ in SIDES:
        x = p.at[f"upperleg.{side}"].x * 1.06
        p.ball((x, -0.045, p.knee), (0.07, 0.06, 0.085), "steel*1.1:metal", p.leg(side), sides=8, rings=4)
        p.loft([((x, 0, p.knee + 0.12), 0.094, 0.1), ((x, 0, p.hip - 0.12), 0.122, 0.13)], plate, p.leg(side), sides=8)
    p.trunk("steel_dark:mail", chest=1.08)
    s = p.shoulder
    p.loft([((0, 0, p.waist + 0.02), 0.17, 0.13), ((0, -0.01, p.waist + 0.16), 0.196, 0.15), ((0, -0.022, p.chest + 0.02), 0.236, 0.178),
            ((0, -0.006, s - 0.02), 0.232, 0.155), ((0, 0, s + 0.05), 0.16, 0.12), ((0, 0, s + 0.075), 0.15, 0.115)], plate, p.torso, sides=12,
           bands=[None, None, None, None, "gold:metal", "gold:metal"])
    p.skirt(plate, p.hip - 0.12, flare=0.07, wave=0.0, full=0.045, trim="gold*0.95:metal")
    p.tabard("player*0.62", p.hip - 0.42, lambda: _dragon(p, (0, -0.212, p.chest + 0.03), 0.26, p.bone("chest")), trim="gold*0.9:cloth")
    p.arms(plate, plate, bracer="steel*1.08:metal")
    p.shoulders("steel*1.05:metal", "gold:metal", size=1.22)
    p.belt("leather", "gold")
    p.cape("cloth_dark*1.1", p.ankle + 0.3, wide=0.3, clasp="gold:metal", trim="gold*0.8:cloth")
    n, w = p.neck, p.follow_head
    p.loft([((0, 0, n - 0.05), 0.16, 0.175), ((0, -0.005, n + 0.05), 0.166, 0.19), ((0, -0.005, n + 0.2), 0.172, 0.2), ((0, 0, n + 0.33), 0.17, 0.195),
            ((0, 0.005, n + 0.43), 0.13, 0.15), ((0, 0.01, n + 0.495), 0.065, 0.08), ((0, 0.01, n + 0.515), 0.015, 0.02)], plate, w, sides=12,
           bands=["gold*0.95:metal", None, None, None, None, None, None])
    for sign in (1, -1):
        slit = Matrix.Translation((sign * 0.068, -0.183, n + 0.225)) @ Matrix.Rotation(sign * 0.4, 4, "Z")
        p.box((0, 0, 0), (0.1, 0.03, 0.05), "cloth_dark*0.3", w, frame=slit)
        p.box((0, -0.01, 0), (0.05, 0.025, 0.022), "@glow_eyes", w, frame=slit)
        for i in range(3):
            p.box((sign * (0.045 + 0.03 * i), -0.186 + 0.014 * i, n + 0.1), (0.012, 0.03, 0.09), "cloth_dark*0.4", w)
    p.box((0, -0.2, n + 0.18), (0.028, 0.03, 0.36), "gold:metal", w)
    p.plate([(-0.17, 0.36), (-0.2, 0.46), (-0.08, 0.58), (0.08, 0.62), (0.22, 0.56), (0.28, 0.42), (0.2, 0.34), (0.1, 0.47), (-0.06, 0.47)], 0.035, "gold:metal", w,
            Matrix.Translation((0, 0, n)) @ Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))))
    p.sword(blade="@glow_eyes", hilt="gold:metal", long=1.35, wide=0.07)
    p.shield("steel_dark*1.1:metal", "gold:metal", "kite", lambda m, w: _dragon(p, m, 0.36, w))


def iria(p):
    """Leo's sister, who throws fire: the same red hair, a road worn robe with embers at the hem."""
    robe = "water*1.2:cloth"
    p.legs("cloth_dark:cloth", "leather:leather", boot_top=0.8)
    p.trunk(robe, chest=0.93, belly=0.92)
    p.skirt(robe, 0.34, flare=0.18, trim="ember*0.95:cloth", slit="cloth_dark:cloth", hold=0.25)
    p.arms("water*1.1:cloth", "skin:skin", cuff="ember*0.95:cloth", wide=1.45)
    p.belt("leather", "gold", high=0.09)
    s = p.shoulder
    p.loft([((0, 0.003, s - 0.06), 0.262, 0.172, {"wave": (0.03, 5)}), ((0, 0.003, s - 0.035), 0.262, 0.17), ((0, 0.003, s + 0.065), 0.18, 0.134), ((0, 0, p.neck + 0.02), 0.09, 0.094)],
           "water*0.85:cloth", p.mantle_weights, sides=16, bands=["gold*0.9:cloth", None, None, None])
    p.ball((0, -0.165, s + 0.015), (0.034, 0.02, 0.04), "@magic_fire", p.bone("chest"), sides=6, rings=4)
    p.head(brow="brick*0.75", jaw=0.88, frown=0.14)
    p.hair("brick*0.95", length=0.36, wide=1.08, fringe=False)
    p.wizard_hat("water*1.2", "gold:metal", brim=0.34, tall=1.1, bend=-1)
    p.staff("magic_fire")


def wren(p):
    """Of the Oakwardens: green on green, fair hair, a pale bow."""
    p.legs("leather*0.95:cloth", "leather*0.8:leather", "leaf_forest:cloth", boot_top=0.95)
    p.trunk("leaf_forest*1.05:cloth", chest=0.93, belly=0.94)
    p.skirt("leaf_forest*1.05:cloth", p.hip - 0.28, flare=0.09, wave=0.09, trim="leaf_fields:cloth")
    p.arms("cloth_pale*0.8:cloth", "leather*0.9:leather", bracer="leather*1.1:leather")
    p.belt("leather", "gold")
    p.pouch(0.15)
    p.shoulders("leaf_fields*0.95:leather", "gold*0.9:metal", size=0.9, plates=1)
    p.cape("leaf_forest*0.85", p.knee + 0.1, wide=0.25, clasp="gold:metal", trim="leaf_fields*0.9:cloth")
    p.scarf("leaf_forest*0.85", knot=False)
    p.quiver("leather", "bone:cloth")
    p.head(brow="straw*0.7", jaw=0.89, frown=0.05)
    p.hair("straw*1.12", length=0.3, wide=1.05)
    for sign in (1, -1):  # a braid on each side
        p.loft([((sign * 0.13, -0.09, p.neck - 0.16), 0.016, 0.016), ((sign * 0.142, -0.1, p.neck - 0.1), 0.03, 0.03), ((sign * 0.148, -0.085, p.neck + 0.05), 0.026, 0.026),
                ((sign * 0.155, -0.06, p.neck + 0.22), 0.03, 0.03)], "straw*1.25:hair", p.head_and_back(), sides=6, bands=["gold:metal", None, None, None])
    p.bow(wood="glow_eyes*0.95:wood", glow="@glow_eyes")


def pim(p):
    """A thief out of a bell tower: all in slate, a face nobody has seen, two bright knives."""
    slate = "stone_dark*1.15:cloth"
    p.legs("stone_dark*0.85:cloth", "cloth_dark:leather", "stone_dark:leather", boot_top=0.95, wide=0.94)
    p.trunk(slate, chest=0.9, belly=0.92)
    p.skirt("stone_dark*0.95:cloth", p.hip - 0.2, flare=0.08, wave=0.12)
    p.arms("stone_dark:cloth", "cloth_dark:leather", bracer="steel_dark:leather")
    for turn in (0.75, -0.75):  # crossed straps
        m = Matrix.Translation((0, 0, p.chest)) @ Matrix.Rotation(turn, 4, "Y")
        p.loft([((0, 0, -0.02), 0.225, 0.146), ((0, 0, 0.02), 0.225, 0.146)], "leather:leather", p.torso, sides=14, frame=m)
    p.ball((0, -0.15, p.chest), (0.04, 0.02, 0.04), "gold:metal", p.bone("chest"), sides=6, rings=4)
    p.belt("leather", "gold")
    p.pouch(0.15)
    p.pouch(-0.15)
    p.cape("stone_dark*1.0", p.hip - 0.25, wide=0.24, trim="stone_dark*0.75:cloth")
    n, w = p.neck, p.follow_head
    p.loft([((0, 0.01, n + 0.02), 0.11, 0.13), ((0, 0.0, n + 0.15), 0.145, 0.165), ((0, 0.0, n + 0.3), 0.15, 0.17), ((0, 0.02, n + 0.42), 0.1, 0.12)], "cloth_dark*0.3", w, sides=10)
    p.loft([((0, -0.01, n + 0.0), 0.1, 0.13), ((0, -0.012, n + 0.1), 0.146, 0.176), ((0, -0.012, n + 0.165), 0.15, 0.176), ((0, 0.0, n + 0.17), 0.1, 0.13)], "cloth_dark*1.25:cloth", w, sides=10)
    for sign in (1, -1):
        p.box((0, 0, 0), (0.06, 0.03, 0.026), "@glow_eyes", w, frame=Matrix.Translation((sign * 0.06, -0.162, n + 0.225)) @ Matrix.Rotation(-sign * 0.22, 4, "Y"))
    p.hood("steel_dark*0.95", peak=1.6, open_at=50, rim="steel_dark*0.75:cloth")
    for sign in (1, -1):  # a thin gold chain over the mantle
        p.box((0, 0, 0), (0.15, 0.018, 0.02), "gold:metal", p.bone("chest"),
              frame=Matrix.Translation((sign * 0.062, -0.19, p.shoulder - 0.03)) @ Matrix.Rotation(-sign * 0.7, 4, "Y"))
    p.dagger("r", "@glow_eyes")
    p.dagger("l", "@glow_eyes")


def _bear(p, fur, teeth=True):
    """A bear's hide with its head worn as a hood."""
    n, w = p.neck, p.follow_head
    p.hood(fur, mantle=False, peak=0.0, open_at=50, rim=f"{fur}*0.8:fur")
    p.ball((0, -0.07, n + 0.45), (0.15, 0.17, 0.1), f"{fur}*1.05:fur", w)
    p.ball((0, -0.24, n + 0.41), (0.075, 0.09, 0.056), f"{fur}*1.3:fur", w)
    p.ball((0, -0.325, n + 0.425), (0.03, 0.02, 0.022), "cloth_dark*0.4", w, sides=6, rings=4)
    for sign in (1, -1):
        p.ball((sign * 0.135, 0.02, n + 0.535), (0.055, 0.03, 0.06), f"{fur}:fur", w, sides=8, rings=4)
        p.ball((sign * 0.133, -0.008, n + 0.532), (0.032, 0.02, 0.036), f"{fur}*1.45:fur", w, sides=6, rings=4)
        p.box((sign * 0.066, -0.198, n + 0.48), (0.026, 0.03, 0.022), "cloth_dark*0.4", w)
        if teeth:
            p.box((sign * 0.045, -0.265, n + 0.355), (0.02, 0.02, 0.05), "bone", w, frame=None, taper=(1.4, 1.4))
    s = p.shoulder
    p.loft([((0, 0.01, s - 0.15), 0.34, 0.23, {"wave": (0.08, 9)}), ((0, 0.01, s - 0.02), 0.32, 0.22, {"wave": (0.05, 9)}), ((0, 0.01, s + 0.08), 0.23, 0.18),
            ((0, 0, n + 0.03), 0.13, 0.14), ((0, 0, n + 0.05), 0.09, 0.09)], f"{fur}*1.1:fur", p.mantle_weights, sides=18)


def oru(p):
    """Shaman of the Reed Clans, under a grey bear. White paint on the brow, storm light on the staff."""
    p.legs("leather*0.9:cloth", "fur*1.2:fur", "bone*0.8:fur", boot_top=0.75)
    p.trunk("fur*1.25:leather", chest=1.04, belly=1.06)
    p.skirt("fur*1.25:leather", p.knee + 0.05, flare=0.14, wave=0.08, trim="bone*0.8:fur", slit="magic_lightning*0.5:cloth")
    p.arms("skin*0.88:skin", "skin*0.88:skin", bracer="bone*0.85:cloth")
    p.belt("leather", "bone", high=0.09)
    p.pouch(0.15, "hide")
    p.head(skin="skin*0.88", brow="bone", jaw=1.05, frown=0.05)
    n, w = p.neck, p.follow_head
    for sign in (1, -1):
        p.box((sign * 0.06, -0.163, n + 0.305), (0.06, 0.02, 0.04), "bone", w)
        p.box((sign * 0.085, -0.142, n + 0.13), (0.06, 0.02, 0.02), "magic_lightning", w, frame=None)
    p.beard("stone_pale*0.9", long=0.2, wide=0.9)
    _bear(p, "stone*0.85")
    p.cape("stone*0.75", p.knee, wide=0.3, trim="stone*0.6:fur")
    for i in range(-3, 4):  # a string of teeth
        p.box((i * 0.045, -0.215 + abs(i) * 0.012, p.shoulder - 0.13 + abs(i) * 0.022), (0.022, 0.02, 0.07), "bone", p.bone("chest"), taper=(1.5, 1))
    p.staff("magic_lightning", wood="wood*0.9:wood", claw="bone:wood")


# --- Soldiers ----------------------------------------------------------------------------------------------------------

def _soldier_mail(p, coat):
    p.legs("cloth_dark*1.1:cloth", "leather*0.85:leather", "leather*1.1:leather", boot_top=0.7)
    p.trunk("steel_dark:mail", chest=1.02)
    p.skirt("steel_dark*0.95:mail", p.hip - 0.2, flare=0.05, wave=0.02, full=0.05)
    p.tabard(coat, p.hip - 0.26)


def swordsman(p):
    _soldier_mail(p, "leather*1.15")
    p.arms("steel_dark:mail", "leather:leather", bracer="leather*1.1:leather")
    p.shoulders("steel_dark*1.2:metal", "steel*0.9:metal", size=0.95, plates=1)
    p.belt("leather*0.8", "steel")
    p.pouch(-0.15)
    p.scarf("steel_dark*0.85", knot=False)
    p.head(brow="bark")
    n, w = p.neck, p.follow_head
    p.hair("bark", length=0.06, fringe=False)
    p.loft([((0, 0.005, n + 0.255), 0.172, 0.192), ((0, 0.005, n + 0.265), 0.184, 0.205), ((0, 0.005, n + 0.315), 0.182, 0.202), ((0, 0.005, n + 0.325), 0.172, 0.192),
            ((0, 0.008, n + 0.42), 0.14, 0.158), ((0, 0.012, n + 0.5), 0.075, 0.085), ((0, 0.014, n + 0.55), 0.01, 0.012)], "steel_dark*1.2:metal", w, sides=12,
           bands=["steel:metal", "steel:metal", "steel:metal", None, None, None, None])
    p.box((0, -0.202, n + 0.225), (0.036, 0.025, 0.14), "steel:metal", w)
    p.sword(blade="bone:metal", hilt="gold*0.8:metal")

    def boss(m, w):
        p.ball((0, 0, 0.0), (0.075, 0.075, 0.05), "steel:metal", w, sides=8, rings=4, frame=m)
    p.shield("leather*1.25:wood", "steel_dark*1.1:metal", "round", boss)


def bowman(p):
    p.legs("cloth_dark*1.1:cloth", "leather*0.85:leather", boot_top=0.65)
    p.trunk("leather*1.2:cloth", chest=0.96)
    p.skirt("leather*1.2:cloth", p.hip - 0.26, flare=0.07, wave=0.05, trim="leather*0.85:cloth")
    p.arms("cloth_pale*0.72:cloth", "leather*0.9:leather", bracer="leather:leather")
    p.belt("leather*0.75", "steel")
    p.pouch(0.15)
    p.quiver("leather*0.95", "bone:cloth")
    p.hood("leaf_fields*0.7", mantle=True, peak=0.2, open_at=54)
    p.head(brow="bark", frown=0.08)
    p.hair("bark*1.1", length=0.0)
    p.bow(wood="wood*1.3:wood")


def skirmisher(p):
    p.legs("bark*1.25:cloth", "leather*0.9:leather", "leather*1.2:leather", boot_top=0.85, wide=0.94)
    p.trunk("leather*1.1:leather", chest=0.92, belly=0.94)
    p.skirt("bark*1.3:cloth", p.hip - 0.16, flare=0.07, wave=0.1)
    p.arms("cloth_dark*1.15:cloth", "leather*0.9:leather", bracer="leather*1.2:leather")
    m = Matrix.Translation((0, 0, p.chest)) @ Matrix.Rotation(0.75, 4, "Y")
    p.loft([((0, 0, -0.025), 0.23, 0.15), ((0, 0, 0.025), 0.23, 0.15)], "leather*0.75:leather", p.torso, sides=14, frame=m)
    p.belt("leather*0.75", "steel")
    p.pouch(-0.15)
    p.head(brow="bark")
    p.hair("bark*1.1", length=0.0)
    p.hood("leather*1.05", peak=1.0, open_at=50, rim="leather*0.8:cloth")
    p.dagger("r", hilt="steel_dark:metal")
    p.dagger("l", hilt="steel_dark:metal")


def _robed_soldier(p, robe, trim, slit, light, band):
    p.legs("cloth_dark:cloth", "leather:leather", boot_top=0.7)
    p.trunk(f"{robe}:cloth", chest=0.96)
    p.skirt(f"{robe}:cloth", 0.42, flare=0.13, trim=trim, slit=slit, hold=0.3)
    p.arms(f"{robe}*0.95:cloth", "skin:skin", cuff=trim, wide=1.35)
    p.belt("leather", "steel")
    p.scarf(f"{robe}*0.8", knot=False)
    p.head(brow="bark")
    p.hair("bark", length=0.06, fringe=False)
    p.staff(light, claw="steel_dark:metal", long=1.45, size=0.085)


def battle_mage(p):
    _robed_soldier(p, "stone_dark*1.15", "ember*0.95:cloth", "ember*0.6:cloth", "magic_fire", "leather")
    p.wizard_hat("stone_dark*1.15", "ember*0.95:cloth", brim=0.3, tall=0.85)
    p.shoulders("leather*1.1:leather", "ember*0.8:leather", size=0.92, plates=1)


def acolyte(p):
    _robed_soldier(p, "stone_pale*0.95", "stone_dark*1.1:cloth", "leaf_forest:cloth", "magic_heal", "stone_dark")
    p.hood("stone_pale*0.8", peak=0.6, open_at=52, rim="leaf_forest*1.1:cloth")


def storm_shaman(p):
    p.legs("cloth_dark:cloth", "fur*1.1:fur", boot_top=0.7)
    p.trunk("leather*1.1:leather")
    p.skirt("leather*1.1:leather", p.hip - 0.45, flare=0.1, wave=0.08, trim="stone_pale*0.8:fur", slit="water*1.2:cloth")
    p.arms("skin*0.88:skin", "skin*0.88:skin", bracer="leather*0.9:leather")
    p.belt("leather*0.75", "bone")
    p.pouch(0.15, "hide")
    p.head(skin="skin*0.88", brow="bark")
    n = p.neck
    for sign in (1, -1):
        p.box((sign * 0.085, -0.142, n + 0.13), (0.055, 0.02, 0.018), "magic_lightning", p.follow_head)
    _bear(p, "stone_pale*0.75", teeth=False)
    p.staff("magic_lightning", claw="bone:wood", long=1.45, size=0.085)


# --- Who is made, and which clips each one brings along ----------------------------------------------------------------

COMMON = ["Hit_A", "Death_A", "Melee_Blocking", "Ranged_Magic_Spellcasting"]
SWORD = ["Idle_A", "Walking_A", "Melee_1H_Attack_Slice_Diagonal"] + COMMON
KNIVES = ["Idle_A", "Running_A", "Melee_Dualwield_Attack_Stab"] + COMMON
BOW = ["Idle_A", "Walking_A", "Ranged_Bow_Draw", "Ranged_Bow_Release", "Melee_1H_Attack_Chop"] + COMMON
STAFF = ["Idle_A_Staff", "Walking_A_Staff", "Ranged_Magic_Shoot", "Melee_1H_Attack_Chop"] + COMMON
RIDER = ["Sit_Chair_Idle_Riding"]

# The clips after a "+" are for the encounters where we meet them (data/visuals/encounters).
PEOPLE = {
    "commander": (jan, RIDER + SWORD), "commander_wizard": (jan_wizard, RIDER + STAFF), "commander_cleric": (jan_cleric, RIDER + STAFF),
    "commander_rogue": (jan_rogue, RIDER + KNIVES), "commander_ranger": (jan_ranger, RIDER + BOW),
    "leo": (leo, SWORD), "cleric": (odell, STAFF), "knight": (bastian, SWORD), "mage": (iria, STAFF),
    "archer": (wren, BOW + ["Ranged_Bow_Aiming_Idle"]), "rogue": (pim, KNIVES + ["Waving"]), "shaman": (oru, STAFF), "swordsman": (swordsman, SWORD), "bowman": (bowman, BOW),
    "skirmisher": (skirmisher, KNIVES), "battle_mage": (battle_mage, STAFF), "acolyte": (acolyte, STAFF), "storm_shaman": (storm_shaman, STAFF),
}
