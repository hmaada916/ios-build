import SwiftUI
import Combine

/// صفحة وحدة: تظليل الآية تحت النص، والمؤشر، والنص نفسه
final class PageCell: UICollectionViewCell {
    let scroll = UIScrollView(), box = UIView(), canvas = PageCanvas(), glow = CAShapeLayer(), picked = CAShapeLayer()
    private var pointer: UIView?, ink: UIColor?
    private(set) var layout: PageLayout?

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.addSubview(scroll); scroll.addSubview(box)
        scroll.showsVerticalScrollIndicator = false; scroll.contentInsetAdjustmentBehavior = .never; scroll.alwaysBounceVertical = false
        box.layer.addSublayer(picked); box.layer.addSublayer(glow); box.addSubview(canvas)
        clipsToBounds = true
    }
    required init?(coder: NSCoder) { fatalError() }

    func show(_ l: PageLayout, _ look: PageLook) {
        layout = l; backgroundColor = look.theme.bg
        scroll.frame = bounds; let r = CGRect(x: 0, y: 0, width: l.size.width, height: l.height)
        box.frame = r; canvas.frame = r; scroll.contentSize = r.size; scroll.isScrollEnabled = l.height > bounds.height + 1; scroll.contentOffset = .zero
        canvas.look = look; canvas.layout = l; glow.path = nil; picked.path = nil; pointer?.removeFromSuperview(); pointer = nil
    }
    private func shape(_ a: Int) -> CGPath {
        let p = CGMutablePath()
        for f in layout?.frames(ayah: a) ?? [] { p.addPath(CGPath(roundedRect: f, cornerWidth: 9, cornerHeight: 9, transform: nil)) }
        return p
    }
    func select(_ a: Int?, _ tint: UIColor) { CATransaction.begin(); CATransaction.setAnimationDuration(0.2); picked.fillColor = tint.withAlphaComponent(0.26).cgColor; picked.path = a.map(shape); CATransaction.commit() }

    /// المؤشر: زجاج حقيقي على iOS 26 وفوق، وتظليل بلون الحجر قبله
    func recite(ayah a: Int?, word w: Int?, _ tint: UIColor, pointer on: Bool) {
        CATransaction.begin(); CATransaction.setAnimationDuration(0.25); glow.fillColor = tint.withAlphaComponent(on ? 0.10 : 0.20).cgColor; glow.path = a.map(shape); CATransaction.commit()
        guard on, let w, let f = layout?.frame(word: w) else { if let p = pointer { UIView.animate(withDuration: 0.2) { p.alpha = 0 } completion: { _ in p.removeFromSuperview() }; pointer = nil }; return }
        if pointer != nil, ink != tint { pointer?.removeFromSuperview(); pointer = nil }     // وقفة عند غلط: المؤشر يحمر
        let first = pointer == nil, v = pointer ?? make(tint); ink = tint
        let jump = !first && abs(v.center.y - f.midY) > 4
        if first || jump { UIView.performWithoutAnimation { v.frame = f; v.layoutIfNeeded() }; if jump { v.alpha = 0 } }
        UIView.animate(withDuration: 0.32, delay: 0, usingSpringWithDamping: 0.82, initialSpringVelocity: 0.4, options: [.allowUserInteraction, .beginFromCurrentState]) { v.frame = f; v.alpha = 1 }
        // بالنص المكبّر: ينزل مع القراءة
        if scroll.isScrollEnabled, !scroll.isDragging, f.maxY > scroll.contentOffset.y + scroll.bounds.height * 0.72 || f.minY < scroll.contentOffset.y + 90 {
            scroll.setContentOffset(CGPoint(x: 0, y: max(0, min(scroll.contentSize.height - scroll.bounds.height, f.minY - scroll.bounds.height * 0.3))), animated: true)
        }
    }
    private func make(_ tint: UIColor) -> UIView {
        let v: UIView
        if #available(iOS 26, *), !UIAccessibility.isReduceTransparencyEnabled {
            let g = UIGlassEffect(style: .clear); g.tintColor = tint.withAlphaComponent(0.36)
            let e = UIVisualEffectView(effect: g); e.cornerConfiguration = .corners(radius: .fixed(13)); v = e
        } else {
            v = UIView(); v.backgroundColor = tint.withAlphaComponent(0.42); v.layer.cornerRadius = 10; v.layer.cornerCurve = .continuous
        }
        box.insertSubview(v, belowSubview: canvas)   // تحت النص دايمًا: الآية تبقى واضحة
        v.isUserInteractionEnabled = false; v.alpha = 0; pointer = v
        return v
    }
}

/// يوصل بين SwiftUI والصفحات
@MainActor
final class MushafControl: ObservableObject {
    @Published var page: Int
    @Published var chrome = true
    @Published var selected: Int?
    fileprivate weak var pager: MushafPager.Coordinator?
    init(page: Int) { self.page = page }
    func go(_ p: Int, animated: Bool = true) { let p = max(1, min(Mushaf.pageCount, p)); page = p; pager?.scroll(to: p, animated: animated) }
    func go(ayah a: Int) { go(Mushaf.shared.page(ofAyah: a), animated: false); selected = nil; pager?.flash(a) }
}

struct MushafPager: UIViewRepresentable {
    @ObservedObject var control: MushafControl
    @ObservedObject var store = QuranStore.shared
    let tint: UIColor

    func makeCoordinator() -> Coordinator { Coordinator(control) }
    func makeUIView(context: Context) -> UICollectionView {
        let f = Flow(); f.minimumLineSpacing = 0; f.minimumInteritemSpacing = 0; f.scrollDirection = store.data.vertical ? .vertical : .horizontal
        let v = PagerView(frame: .zero, collectionViewLayout: f)
        v.semanticContentAttribute = .forceLeftToRight; v.contentInsetAdjustmentBehavior = .never
        v.showsHorizontalScrollIndicator = false; v.showsVerticalScrollIndicator = false; v.isPagingEnabled = !store.data.vertical
        v.register(PageCell.self, forCellWithReuseIdentifier: "p")
        let c = context.coordinator
        v.dataSource = c; v.delegate = c; c.view = v; control.pager = c
        v.onSize = { [weak c] in c?.resized() }; v.onPlace = { [weak c] in c?.place() }
        v.addGestureRecognizer(UITapGestureRecognizer(target: c, action: #selector(Coordinator.tap(_:))))
        let h = UILongPressGestureRecognizer(target: c, action: #selector(Coordinator.hold(_:))); h.minimumPressDuration = 0.32; v.addGestureRecognizer(h)
        v.addGestureRecognizer(UIPinchGestureRecognizer(target: c, action: #selector(Coordinator.pinch(_:))))
        c.watch()
        return v
    }
    func updateUIView(_ v: UICollectionView, context: Context) {
        let c = context.coordinator; c.tint = tint
        let f = v.collectionViewLayout as! UICollectionViewFlowLayout, want: UICollectionView.ScrollDirection = store.data.vertical ? .vertical : .horizontal
        if f.scrollDirection != want { f.scrollDirection = want; v.isPagingEnabled = !store.data.vertical; c.reload() }
        c.refresh()
    }

    /// الصفحة التالية يسار دايمًا، ورقمها محسوب من عندنا: ممنوع النظام يقلبها مرة ثانية
    final class Flow: UICollectionViewFlowLayout { override var flipsHorizontallyInOppositeLayoutDirection: Bool { false } }
    final class PagerView: UICollectionView {
        var onSize: (() -> Void)?, onPlace: (() -> Void)?
        private var last = CGSize.zero
        override func layoutSubviews() {
            let s = bounds.size, new = s != last && s.width > 0
            if new { last = s; onSize?() }
            super.layoutSubviews()
            if new { onPlace?() }      // بنفس اللحظة: ما تبين صفحة ثانية وقت ما يطلع المصحف
        }
    }

    @MainActor final class Coordinator: NSObject, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
        let control: MushafControl
        weak var view: UICollectionView?
        var tint = UIColor.white
        private var bag: Set<AnyCancellable> = []
        private var cache: [String: PageLayout] = [:]
        private var lastZoom: CGFloat = 0, lastLook = PageLook()
        private var dwell: Task<Void, Never>?
        private var store: QuranStore { .shared }
        private var reciter: Reciter { .shared }
        private var listener: Listener { .shared }
        /// صوت القارئ أو صوتك أنت، الصفحة تتبع اللي شغّال
        private var ayah: Int? { reciter.ayah ?? listener.ayah }
        private var word: Int? { reciter.ayah == nil ? listener.word : reciter.word }
        private var ink: UIColor { reciter.ayah == nil && listener.stuck != nil ? PageLook.red : tint }
        init(_ c: MushafControl) { control = c }

        private var vertical: Bool { store.data.vertical }
        private func item(_ p: Int) -> IndexPath { IndexPath(item: vertical ? p - 1 : Mushaf.pageCount - p, section: 0) }
        private func page(_ i: IndexPath) -> Int { vertical ? i.item + 1 : Mushaf.pageCount - i.item }

        func watch() {
            reciter.$word.combineLatest(reciter.$ayah).receive(on: RunLoop.main).sink { [weak self] _ in self?.followVoice() }.store(in: &bag)
            listener.$word.combineLatest(listener.$ayah, listener.$stuck).receive(on: RunLoop.main).sink { [weak self] _ in self?.followVoice() }.store(in: &bag)
            control.$selected.receive(on: RunLoop.main).sink { [weak self] a in guard let s = self else { return }; s.cells { $0.select(a, s.tint) } }.store(in: &bag)
        }
        private func cells(_ f: (PageCell) -> Void) { view?.visibleCells.compactMap { $0 as? PageCell }.forEach(f) }

        private func look() -> PageLook {
            var k = PageLook(); k.theme = store.theme; k.tint = tint; k.hide = store.hide; k.shown = store.shown; k.wrong = store.wrong; k.soft = store.soft; k.focus = store.focus; k.bare = control.chrome && !vertical && store.focus == nil
            for m in store.data.marks { k.marks[m.ayah] = UIColor(m.stone.tint) }
            return k
        }
        private func layout(_ p: Int) -> PageLayout {
            let s = view?.bounds.size ?? .zero, w = view?.window?.safeAreaInsets ?? .zero, z = CGFloat(store.data.zoom)
            let k = "\(p)-\(Int(s.width))x\(Int(s.height))-\(z)-\(vertical)"
            if let l = cache[k] { return l }
            if cache.count > 12 { cache.removeAll() }
            let ins = vertical ? UIEdgeInsets(top: 6, left: 0, bottom: 4, right: 0) : UIEdgeInsets(top: max(w.top, 20), left: 0, bottom: w.bottom, right: 0)
            let l = PageLayout(page: p, size: vertical ? CGSize(width: s.width, height: s.width * 1.98) : s, insets: ins, flow: z > 1.04 ? z : nil)
            cache[k] = l; return l
        }

        // MARK: المصدر
        func collectionView(_ v: UICollectionView, numberOfItemsInSection s: Int) -> Int { Mushaf.pageCount }
        func collectionView(_ v: UICollectionView, cellForItemAt i: IndexPath) -> UICollectionViewCell {
            let c = v.dequeueReusableCell(withReuseIdentifier: "p", for: i) as! PageCell
            c.show(layout(page(i)), look()); c.canvas.onActivate = { [weak self] a in self?.control.selected = a }
            c.select(control.selected, tint); c.recite(ayah: ayah, word: word, ink, pointer: store.data.pointer || listener.stuck != nil)
            return c
        }
        /// الصفحة المجهّزة من قبل تاخذ آخر شكل (علامة جديدة، أدوات ظاهرة) قبل ما تطلع
        func collectionView(_ v: UICollectionView, willDisplay c: UICollectionViewCell, forItemAt i: IndexPath) { (c as? PageCell)?.canvas.look = look() }
        func collectionView(_ v: UICollectionView, layout l: UICollectionViewLayout, sizeForItemAt i: IndexPath) -> CGSize {
            guard vertical else { return v.bounds.size }
            // الطولي: ارتفاع الصفحة المكبّرة يحتاج توزيعها، فنحسبه تقريبًا بنسبة التكبير ثم يكمل بالتمرير داخلها
            return CGSize(width: v.bounds.width, height: store.data.zoom > 1.04 ? v.bounds.height : v.bounds.width * 1.98)
        }
        func resized() {
            cache.removeAll(); view?.collectionViewLayout.invalidateLayout()
            view?.reloadData()
            DispatchQueue.main.async { [weak self] in guard let s = self else { return }; s.scroll(to: s.control.page, animated: false) }
        }
        /// مكان الصفحة بس، بدون ما يسجّل زيارة (داخل توزيع الشاشة)
        func place() { view?.scrollToItem(at: item(control.page), at: vertical ? .top : .centeredHorizontally, animated: false) }
        func reload() { cache.removeAll(); view?.reloadData(); view?.layoutIfNeeded(); scroll(to: control.page, animated: false) }
        func refresh() {
            let z = CGFloat(store.data.zoom); if lastZoom == 0 { lastZoom = z }
            if z != lastZoom { lastZoom = z; view?.collectionViewLayout.invalidateLayout(); reload() }
            let k = look(); if k != lastLook { lastLook = k; view?.backgroundColor = k.theme.bg; cells { $0.canvas.look = k; $0.backgroundColor = k.theme.bg } }
        }
        func scroll(to p: Int, animated: Bool) {
            guard let v = view, v.bounds.width > 0 else { return }
            v.scrollToItem(at: item(p), at: vertical ? .top : .centeredHorizontally, animated: animated && abs(p - current()) < 3)
            settle(p)
        }
        private func current() -> Int {
            guard let v = view, v.bounds.width > 0 else { return control.page }
            let c = CGPoint(x: v.contentOffset.x + v.bounds.width / 2, y: v.contentOffset.y + v.bounds.height * 0.4)
            return v.indexPathForItem(at: c).map(page) ?? control.page
        }
        private func settle(_ p: Int) {
            if control.page != p { control.page = p; if store.hide != .none { store.shown = [] } }
            store.visited(p); dwell?.cancel()
            dwell = Task { try? await Task.sleep(nanoseconds: 8_000_000_000); if !Task.isCancelled { store.finished(p) } }
        }
        func scrollViewDidEndDecelerating(_ s: UIScrollView) { settle(current()) }
        func scrollViewDidEndDragging(_ s: UIScrollView, willDecelerate d: Bool) { if !d { settle(current()) } }
        func scrollViewWillBeginDragging(_ s: UIScrollView) { if control.selected != nil { control.selected = nil } }
        func flash(_ a: Int) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in guard let s = self else { return }; s.cells { $0.select(a, s.tint) } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in guard let s = self, s.control.selected == nil else { return }; s.cells { $0.select(nil, s.tint) } }
        }

        // MARK: التلاوة
        private func followVoice() {
            if let a = ayah {
                let w = word ?? Mushaf.shared.ayahs[a], p = Mushaf.shared.page(ofWord: w)
                if p != control.page, let v = view, !v.isDragging, !v.isDecelerating { scroll(to: p, animated: true) }
                if store.hide != .none, let x = word, !store.shown.contains(x) { store.shown.formUnion(Mushaf.shared.ayahs[a]...x) }
            }
            cells { $0.recite(ayah: ayah, word: word, ink, pointer: store.data.pointer || listener.stuck != nil) }
        }

        // MARK: اللمس
        private func token(_ g: UIGestureRecognizer) -> (PageCell, PageLayout, PageLayout.Tok)? {
            guard let v = view, let i = v.indexPathForItem(at: g.location(in: v)), let c = v.cellForItem(at: i) as? PageCell, let l = c.layout, let t = l.hit(g.location(in: c.box)) else { return nil }
            return (c, l, t)
        }
        @objc func tap(_ g: UITapGestureRecognizer) {
            if control.selected != nil { control.selected = nil; return }
            if store.hide != .none, let (c, _, t) = token(g), c.canvas.hidden(t) { store.shown.insert(t.ref); UISelectionFeedbackGenerator().selectionChanged(); return }
            withAnimation(.easeInOut(duration: 0.22)) { control.chrome.toggle() }
        }
        @objc func hold(_ g: UILongPressGestureRecognizer) {
            guard g.state == .began, let (_, l, t) = token(g) else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred(); control.selected = l.ayah(of: t)
        }
        private var pinchStart = 1.0
        @objc func pinch(_ g: UIPinchGestureRecognizer) {
            guard let v = view, let c = v.cellForItem(at: item(control.page)) as? PageCell else { return }
            switch g.state {
            case .began: pinchStart = store.data.zoom
            case .changed:
                let z = max(0.94, min(2.6, pinchStart * g.scale)), k = z / pinchStart
                c.box.transform = CGAffineTransform(scaleX: k, y: k)
            case .ended, .cancelled:
                var z = (max(1, min(2.4, pinchStart * g.scale)) * 20).rounded() / 20; if z < 1.12 { z = 1 }
                c.box.transform = .identity
                UIView.transition(with: v, duration: 0.25, options: .transitionCrossDissolve) { self.store.data.zoom = z; self.refresh() }
            default: break
            }
        }
    }
}
