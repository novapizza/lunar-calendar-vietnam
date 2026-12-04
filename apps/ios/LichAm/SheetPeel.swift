import SwiftUI
import UIKit
import QuartzCore
import Observation
import LunarCore

// The tear-off sheet's finger-driven peel (Android's SheetPeel / SheetCurl, the web's
// components/SheetPeel.tsx): a finger in the bottom 30 % of the paper grabs its bottom edge (a bottom
// corner when near a side) and the paper follows the finger in any direction, folded round a
// cylinder; let go after a flick or past three quarters of the sheet and it tears off and flies on
// in the flick's direction (the next day), else it settles back. The next day shows underneath while
// a finger holds the sheet. Above the bottom zone a sideways swipe steps a day with the page curl
// (TearOffSheet's PageCurl).
//
// UIPageViewController's own curl replaced this on iOS until 2026-12-04: it turns sideways only and
// its corner stops at the sheet's middle when pulled up (user, iPhone, build 167).

/// Where the sheet folds, from a finger: Android's Peel. Points, origin at the paper's top-left, y down.
///
/// The grab point G on the bottom edge and the edge's outward normal e; the finger's travel Δ moves G
/// with it. Paper turned over a cylinder of radius r puts G under the finger when, with v = -Δ and the
/// fold normal n (towards the peeling side), G sits d0 = (v·n + πr·lift)/2 past the fold. n starts as
/// e (a fresh touch lifts the edge at once) and turns to v as the finger travels.
enum Peel {
    struct Grab { var gx, gy, ex, ey: CGFloat }
    struct Fold { var fx, fy, nx, ny, reach: CGFloat }

    /// A bottom corner when the touch is within [zone] of a side, else the bottom edge under the finger.
    static func grabBottom(x: CGFloat, w: CGFloat, h: CGFloat, zone: CGFloat) -> Grab {
        let s = CGFloat(0.5).squareRoot()
        if x <= zone { return Grab(gx: 0, gy: h, ex: -s, ey: s) }
        if w - x <= zone { return Grab(gx: w, gy: h, ex: s, ey: s) }
        return Grab(gx: x, gy: h, ex: 0, ey: 1)
    }

    /// The fold for a grab, the finger's travel (dx, dy), radius r and lift 0…1.
    static func foldFor(_ g: Grab, dx: CGFloat, dy: CGFloat, r: CGFloat, lift: CGFloat) -> Fold {
        let vx = -dx, vy = -dy
        let bx = vx + g.ex * .pi * r, by = vy + g.ey * .pi * r
        let l = hypot(bx, by)
        let len = l > 0 ? l : 1
        let nx = bx / len, ny = by / len
        let reach = max(0, vx * nx + vy * ny)
        let d0 = (reach + .pi * r * lift) / 2
        return Fold(fx: g.gx - nx * d0, fy: g.gy - ny * d0, nx: nx, ny: ny, reach: reach)
    }

    /// How far the paper reaches from the grab across the sheet along -n.
    static func span(_ g: Grab, nx: CGFloat, ny: CGFloat, w: CGFloat, h: CGFloat) -> CGFloat {
        max(g.gx * nx + g.gy * ny, (g.gx - w) * nx + g.gy * ny, g.gx * nx + (g.gy - h) * ny, (g.gx - w) * nx + (g.gy - h) * ny)
    }

    /// Cylinder radius: a little under a tenth of the short side, 16–42 pt.
    static func radius(w: CGFloat, h: CGFloat) -> CGFloat { min(42, max(16, min(w, h) * 0.085)) }

    static func easeOut(_ t: CGFloat) -> CGFloat { let u = 1 - min(max(t, 0), 1); return 1 - u * u * u }
}

/// Runs the peel: the finger's moves, the settle back and the tear-off, one step per display frame.
@Observable
final class PeelController {
    /// One frame: a point on the fold line, the unit normal towards the peeling side, the radius; the
    /// turning sheet's opacity.
    struct Curl: Equatable { var fx, fy, nx, ny, r, opacity: CGFloat }

    /// The frame on show (nil = nothing turning).
    private(set) var curl: Curl?
    /// A finger holds the sheet, or it is settling or flying off: the next day shows underneath.
    private(set) var peeking = false

    /// The paper's size (set by TearOffSheet's layout).
    @ObservationIgnored var size: CGSize = .zero
    /// Torn off: go to the next day.
    @ObservationIgnored var onTorn: () -> Void = {}

    private struct Drag { var grab: Peel.Grab; var dx: CGFloat = 0; var dy: CGFloat = 0; var lift: CGFloat = 0 }
    private struct Tear { var grab: Peel.Grab; var dx, dy, ux, uy, speed: CGFloat; var fade: CGFloat = 0 }
    private enum Mode { case idle, drag(Drag), back(Drag, from: Drag, t: CGFloat), tear(Tear) }

    @ObservationIgnored private var mode: Mode = .idle
    @ObservationIgnored private var silent = false
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var last: CFTimeInterval = 0

    private var r: CGFloat { Peel.radius(w: size.width, h: size.height) }

    private func frame(_ f: Peel.Fold, _ opacity: CGFloat) -> Curl {
        Curl(fx: f.fx, fy: f.fy, nx: f.nx, ny: f.ny, r: r, opacity: opacity)
    }

    /// True once after a tear-off: the page curl shows the new day without its own turn.
    func takeSilent() -> Bool { defer { silent = false }; return silent }

    // ---- gestures ----

    /// A finger grabbed the paper at x: starts curling its bottom edge. False while a sheet is still flying off.
    func begin(x: CGFloat) -> Bool {
        if case .tear = mode { return false }
        let w = size.width, h = size.height
        guard w > 0, h > 0 else { return false }
        let zone = max(44, min(w, h) * 0.2)
        mode = .drag(Drag(grab: Peel.grabBottom(x: x, w: w, h: h, zone: zone)))
        peeking = true
        step(0)
        run()
        return true
    }

    func move(dx: CGFloat, dy: CGFloat) {
        guard case .drag(var d) = mode else { return }
        d.dx = dx; d.dy = dy
        mode = .drag(d)
        curl = frame(Peel.foldFor(d.grab, dx: dx, dy: dy, r: r, lift: Peel.easeOut(d.lift)), 1)
    }

    /// Let go with the finger's velocity (vx, vy) in pt/ms: tear off after a flick away from the grab
    /// or past three quarters of the sheet, else settle back.
    func release(dx: CGFloat, dy: CGFloat, vx: CGFloat, vy: CGFloat) {
        guard case .drag(var d) = mode else { return }
        d.dx = dx; d.dy = dy
        let f = Peel.foldFor(d.grab, dx: dx, dy: dy, r: r, lift: 1)
        let along = -(vx * f.nx + vy * f.ny)
        let share = f.reach / max(1, Peel.span(d.grab, nx: f.nx, ny: f.ny, w: size.width, h: size.height))
        if hypot(dx, dy) > 12 && (along > 0.45 || share > 0.75) {
            let len = hypot(vx, vy)
            let ux = len > 0.3 ? vx / len : -f.nx, uy = len > 0.3 ? vy / len : -f.ny
            mode = .tear(Tear(grab: d.grab, dx: dx, dy: dy, ux: ux, uy: uy, speed: max(0.9, len)))
        } else {
            mode = .back(d, from: d, t: 0)
        }
        run()
    }

    /// The finger was taken away (the gesture cancelled): put the paper back.
    func settle() {
        guard case .drag(let d) = mode else { return }
        mode = .back(d, from: d, t: 0)
        run()
    }

    // ---- animation ----

    private func step(_ dt: CGFloat) {
        switch mode {
        case .idle:
            break
        case .drag(var d):
            d.lift = min(1, d.lift + dt / 110) // ~110 ms to curl a fresh touch
            mode = .drag(d)
            curl = frame(Peel.foldFor(d.grab, dx: d.dx, dy: d.dy, r: r, lift: Peel.easeOut(d.lift)), 1)
        case .back(var d, let from, var t):
            t += dt
            let k = Peel.easeOut(min(1, t / 240))
            d.dx = from.dx * (1 - k); d.dy = from.dy * (1 - k); d.lift = from.lift * (1 - k)
            mode = .back(d, from: from, t: t)
            curl = frame(Peel.foldFor(d.grab, dx: d.dx, dy: d.dy, r: r, lift: d.lift), 1)
            if t >= 240 { finish() }
        case .tear(var m):
            m.speed *= pow(1.06, dt / 16) // accelerate away
            m.dx += m.ux * m.speed * dt
            m.dy += m.uy * m.speed * dt
            let f = Peel.foldFor(m.grab, dx: m.dx, dy: m.dy, r: r, lift: 1)
            // The whole sheet has turned once G has travelled twice the span plus half the cylinder.
            if f.reach > 2 * Peel.span(m.grab, nx: f.nx, ny: f.ny, w: size.width, h: size.height) + .pi * r {
                m.fade = min(1, m.fade + 0.12 * dt / 16)
            }
            mode = .tear(m)
            curl = frame(f, 1 - m.fade)
            if m.fade >= 1 { finish() }
        }
    }

    /// Ends the run; the overlay goes and the day changes in the same update.
    private func finish() {
        var torn = false
        if case .tear = mode { torn = true }
        mode = .idle
        stop()
        curl = nil
        peeking = false
        if torn {
            silent = true
            onTorn()
        }
    }

    private final class Target: NSObject {
        weak var owner: PeelController?
        @objc func tick(_ l: CADisplayLink) { owner?.tick(l) }
    }

    private func run() {
        guard link == nil else { return }
        let target = Target()
        target.owner = self
        let l = CADisplayLink(target: target, selector: #selector(Target.tick(_:)))
        last = CACurrentMediaTime()
        l.add(to: .main, forMode: .common)
        link = l
    }

    private func stop() {
        link?.invalidate()
        link = nil
    }

    fileprivate func tick(_ l: CADisplayLink) {
        let dt = min(max((l.timestamp - last) * 1000, 0), 50)
        last = l.timestamp
        step(CGFloat(dt))
        if case .idle = mode { stop() }
    }

    deinit { link?.invalidate() }
}

/// The bottom 30 % of the paper: a pan here peels the sheet. The page's scroll view waits for it to
/// fail, so a drag that starts here never scrolls the page (Android: the bottom zone keeps its touches).
struct PeelPad: UIViewRepresentable {
    let controller: PeelController

    func makeCoordinator() -> Coordinator { Coordinator(controller) }

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .clear
        v.isAccessibilityElement = false
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan(_:)))
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        v.addGestureRecognizer(pan)
        return v
    }

    func updateUIView(_ v: UIView, context: Context) { context.coordinator.controller = controller }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var controller: PeelController
        private var started = false

        init(_ controller: PeelController) { self.controller = controller }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            let t = g.translation(in: g.view)
            switch g.state {
            case .began:
                // Where the finger came down: the pan begins only after it has moved a little.
                started = controller.begin(x: g.location(in: g.view).x - t.x)
                if started { controller.move(dx: t.x, dy: t.y) }
            case .changed:
                if started { controller.move(dx: t.x, dy: t.y) }
            case .ended:
                if started {
                    let v = g.velocity(in: g.view)
                    controller.release(dx: t.x, dy: t.y, vx: v.x / 1000, vy: v.y / 1000)
                }
                started = false
            case .cancelled, .failed:
                if started { controller.settle() }
                started = false
            default:
                break
            }
        }

        /// The page's scroll view begins only once this pan has failed.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other.view is UIScrollView
        }
    }
}

/// A polygon in the paper's coordinates.
private struct Poly: Shape {
    let points: [CGPoint]
    func path(in rect: CGRect) -> Path { Peel.path(points) }
}

extension Peel {
    static func path(_ pts: [CGPoint]) -> Path {
        var p = Path()
        guard let first = pts.first else { return p }
        p.move(to: first)
        for q in pts.dropFirst() { p.addLine(to: q) }
        p.closeSubpath()
        return p
    }

    /// The paper's outline: square top, 20 pt rounded bottom corners (SheetPage's clip).
    static func page(w: CGFloat, h: CGFloat, corner: CGFloat = 20) -> [CGPoint] {
        var pts = [CGPoint(x: 0, y: 0), CGPoint(x: w, y: 0)]
        let steps = 8
        for i in 0...steps { // bottom right: from (w, h - c) to (w - c, h)
            let a = CGFloat(i) / CGFloat(steps) * .pi / 2
            pts.append(CGPoint(x: w - corner + corner * cos(a), y: h - corner + corner * sin(a)))
        }
        for i in 0...steps { // bottom left: from (c, h) to (0, h - c)
            let a = .pi / 2 + CGFloat(i) / CGFloat(steps) * .pi / 2
            pts.append(CGPoint(x: corner + corner * cos(a), y: h - corner + corner * sin(a)))
        }
        return pts
    }

    /// [poly] cut to where [f] ≥ 0 (f linear): Sutherland–Hodgman against one half-plane.
    static func clip(_ poly: [CGPoint], _ f: (CGPoint) -> CGFloat) -> [CGPoint] {
        guard poly.count > 2 else { return [] }
        var out: [CGPoint] = []
        for i in poly.indices {
            let p = poly[i], q = poly[(i + 1) % poly.count]
            let fp = f(p), fq = f(q)
            if fp >= 0 { out.append(p) }
            if (fp >= 0) != (fq >= 0) {
                let u = fp / (fp - fq)
                out.append(CGPoint(x: p.x + (q.x - p.x) * u, y: p.y + (q.y - p.y) * u))
            }
        }
        return out.count > 2 ? out : []
    }

    /// [poly] with no side longer than [step], so a curved mapping bends its sides.
    static func densify(_ poly: [CGPoint], step: CGFloat = 4) -> [CGPoint] {
        var out: [CGPoint] = []
        for i in poly.indices {
            let p = poly[i], q = poly[(i + 1) % poly.count]
            let n = max(1, Int((hypot(q.x - p.x, q.y - p.y) / step).rounded(.up)))
            for k in 0..<n {
                let u = CGFloat(k) / CGFloat(n)
                out.append(CGPoint(x: p.x + (q.x - p.x) * u, y: p.y + (q.y - p.y) * u))
            }
        }
        return out
    }
}

/// The outlines of one frame (seen from straight above): the flat paper, the shadow's area, the
/// curl's side still facing up and the turned-over back. A point d = (p − F)·n past the fold lies
/// flat for d ≤ 0, wraps round the cylinder for 0 < d < πr (seen at F + n·r·sin(d/r)) and lies
/// turned over beyond, d − πr back from the fold. The back (d > πr/2) is the higher layer.
private struct PeelShapes {
    let flat: [CGPoint]
    let lifted: [CGPoint]
    let front: [CGPoint]
    let back: [CGPoint]

    init(_ s: PeelController.Curl, w: CGFloat, h: CGFloat) {
        let page = Peel.page(w: w, h: h)
        let d = { (p: CGPoint) in (p.x - s.fx) * s.nx + (p.y - s.fy) * s.ny }
        let half = .pi * s.r / 2
        let project = { (p: CGPoint) -> CGPoint in
            let dd = d(p)
            guard dd > 0 else { return p }
            let bx = p.x - s.nx * dd, by = p.y - s.ny * dd
            let k = dd < .pi * s.r ? s.r * sin(dd / s.r) : -(dd - .pi * s.r)
            return CGPoint(x: bx + s.nx * k, y: by + s.ny * k)
        }
        flat = Peel.clip(page) { -d($0) }
        lifted = Peel.clip(page) { d($0) }
        front = Peel.densify(Peel.clip(lifted) { half - d($0) }).map(project)
        back = Peel.densify(Peel.clip(page) { d($0) - half }).map(project)
    }
}

/// The peel on show: the next day underneath, the shadow the lifted paper casts on it, the current
/// sheet cut along the fold, the rings, then the curl (its face side, then the cream back).
struct PeelScene: View {
    let controller: PeelController
    let day: SolarDate
    let now: Date
    let width: CGFloat
    let maxNumber: CGFloat
    let personal: [LunarEvent]
    @Environment(\.colors) private var c

    var body: some View {
        let w = controller.size.width, h = controller.size.height
        page(day.plusDays(1))
            .overlay(alignment: .topLeading) { rings(w) }
            .overlay(alignment: .topLeading) {
                if let s = controller.curl, w > 0, h > 0 {
                    turning(s, PeelShapes(s, w: w, h: h), w: w, h: h)
                } else {
                    page(day).overlay(alignment: .topLeading) { rings(w) }
                }
            }
    }

    private func page(_ d: SolarDate) -> some View {
        SheetPage(day: d, now: now, width: width, maxNumber: maxNumber, personal: personal, onPrev: {}, onNext: {})
            .frame(maxHeight: .infinity, alignment: .top)
    }

    private func rings(_ w: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            SheetRing().offset(x: w * 0.26, y: -18)
            SheetRing().offset(x: w * 0.74 - 9, y: -18)
        }
    }

    private func turning(_ s: PeelController.Curl, _ g: PeelShapes, w: CGFloat, h: CGFloat) -> some View {
        let f = CGPoint(x: s.fx, y: s.fy)
        // Darker towards the cylinder's edge (n·r past the fold), as a light from the viewer:
        // lit = cos θ = √(1 − t²) where t = sin θ is the distance across the cylinder.
        let shadeStops = [0, 0.4, 0.7, 0.85, 0.95, 1].map { t in
            Gradient.Stop(color: .black.opacity(0.58 * (1 - (1 - t * t).squareRoot())), location: t)
        }
        let edge = CGPoint(x: s.fx + s.nx * s.r, y: s.fy + s.ny * s.r)
        // The shadow on the sheet underneath: darkest at the fold, gone 7 radii on (smoothstep).
        let castStops = (0...8).map { i -> Gradient.Stop in
            let t = Double(i) / 8
            return Gradient.Stop(color: .black.opacity(0.38 * (1 - t * t * (3 - 2 * t))), location: t)
        }
        let castEnd = CGPoint(x: s.fx + s.nx * 7 * s.r, y: s.fy + s.ny * 7 * s.r)
        // The back of the paper: cream warmed by the palette's gold (as Android and the web).
        let accent = c.heroAccent
        let backTop = Color(hex: "#FBF7EF").mix(accent, 0.18), backBottom = Color(hex: "#EFE6D6").mix(accent, 0.32)
        // Room round the sheet for the flap to leave it (the web's MARGIN_X / MARGIN_Y).
        let mx = (w * 0.6).rounded(), my = (h * 0.45).rounded()

        return ZStack(alignment: .topLeading) {
            Canvas { ctx, _ in
                ctx.fill(Peel.path(g.lifted), with: .linearGradient(Gradient(stops: castStops), startPoint: f, endPoint: castEnd))
            }
            page(day).mask { Poly(points: g.flat) }
            rings(w)
            page(day).mask { Poly(points: g.front) }
            Canvas { ctx, _ in
                ctx.fill(Peel.path(g.front), with: .linearGradient(Gradient(stops: shadeStops), startPoint: f, endPoint: edge))
            }
        }
        .frame(width: w, height: h, alignment: .topLeading)
        .overlay(alignment: .topLeading) {
            Canvas { ctx, _ in
                ctx.translateBy(x: mx, y: my)
                let back = Peel.path(g.back)
                ctx.drawLayer { l in
                    l.addFilter(.shadow(color: .black.opacity(0.25), radius: 4, x: 0, y: 1))
                    l.fill(back, with: .linearGradient(Gradient(colors: [backTop, backBottom]),
                                                       startPoint: .zero, endPoint: CGPoint(x: w * 0.36, y: h)))
                }
                ctx.fill(back, with: .linearGradient(Gradient(stops: shadeStops), startPoint: f, endPoint: edge))
            }
            .frame(width: w + 2 * mx, height: h + 2 * my)
            .offset(x: -mx, y: -my)
        }
        .opacity(s.opacity)
        .allowsHitTesting(false)
    }
}
