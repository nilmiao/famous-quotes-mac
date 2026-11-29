import QuoteKit
import AppKit
import Combine
import SwiftUI

enum DeckMove {
    case next
    case previous
    case jump(Int)
}

/// 外部（按钮、快捷键、触控板）通过它让卡片堆翻页，动画由 DeckView 统一负责。
final class DeckController: ObservableObject {
    let moves = PassthroughSubject<DeckMove, Never>()
    func send(_ move: DeckMove) { moves.send(move) }
}

/// 卡片堆：顶上是当前这张，底下垫着即将露出的那张。
/// 向左拖或左滑到下一张，向右回上一张，松手不够远则弹回。
struct DeckView<Card: View>: View {
    @EnvironmentObject private var store: QuoteStore
    @ObservedObject var controller: DeckController
    @ViewBuilder var card: (Quote, Int) -> Card

    private let offsetState = State<CGFloat>(initialValue: 0)

    private var offset: CGFloat {

        get { offsetState.wrappedValue }

        nonmutating set { offsetState.wrappedValue = newValue }

    }
    private let targetState = State<Int?>(initialValue: nil)
    private var target: Int? {
        get { targetState.wrappedValue }
        nonmutating set { targetState.wrappedValue = newValue }
    }
    private let busyState = State<Bool>(initialValue: false)
    private var busy: Bool {
        get { busyState.wrappedValue }
        nonmutating set { busyState.wrappedValue = newValue }
    }

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            let progress = min(abs(offset) / (width * 0.55), 1)
            let under = target ?? store.neighbor(step: offset > 0 ? -1 : 1)

            ZStack {
                card(store.quote(at: under), under)
                    .scaleEffect(0.93 + 0.07 * progress)
                    .opacity(0.3 + 0.7 * progress)
                    .allowsHitTesting(false)

                card(store.current, store.index)
                    .compositingGroup()
                    .shadow(color: Theme.shadow(0.45), radius: 30, y: 18)
                    .offset(x: offset)
                    .rotationEffect(.degrees(Double(offset / width) * 5), anchor: .bottom)
                    .gesture(dragGesture(width: width))
            }
            .onReceive(controller.moves) { perform($0, width: width) }
        }
    }

    private func dragGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                guard !busy else { return }
                offset = value.translation.width
            }
            .onEnded { value in
                guard !busy else { return }
                let travelled = value.translation.width
                let predicted = value.predictedEndTranslation.width
                let threshold = width * 0.18
                var direction: CGFloat = 0
                if travelled < -threshold || predicted < -width * 0.5 {
                    direction = -1
                } else if travelled > threshold || predicted > width * 0.5 {
                    direction = 1
                }
                let destination = store.neighbor(step: direction < 0 ? 1 : -1)
                // 没拖够，或者只看收藏时只有这一张可看：弹回原位
                if direction == 0 || destination == store.index {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.78)) { offset = 0 }
                } else {
                    fly(direction: direction, to: destination, width: width)
                }
            }
    }

    private func perform(_ move: DeckMove, width: CGFloat) {
        guard !busy else { return }
        let direction: CGFloat
        let destination: Int
        switch move {
        case .next:
            direction = -1
            destination = store.neighbor(step: 1)
        case .previous:
            direction = 1
            destination = store.neighbor(step: -1)
        case .jump(let index):
            direction = -1
            destination = store.wrapped(index)
        }
        guard destination != store.index else { return }
        fly(direction: direction, to: destination, width: width)
    }

    private func fly(direction: CGFloat, to newIndex: Int, width: CGFloat) {
        busy = true
        target = newIndex
        withAnimation(.easeIn(duration: 0.24)) {
            offset = direction * width * 1.2
        } completion: {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                store.index = newIndex
                offset = 0
                target = nil
            }
            busy = false
        }
    }
}

/// 监听触控板双指横滑。SwiftUI 的 DragGesture 在 macOS 上只认按住拖动，
/// 双指滑动要从 scrollWheel 事件里读，每次手势只触发一次翻页。
struct ScrollSwipeMonitor: NSViewRepresentable {
    var onSwipe: (DeckMove) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.attach(to: view)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.onSwipe = onSwipe
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.detach()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onSwipe: onSwipe) }

    final class Coordinator {
        var onSwipe: (DeckMove) -> Void
        private weak var view: NSView?
        private var monitor: Any?
        private var sumX: CGFloat = 0
        private var sumY: CGFloat = 0
        private var fired = false

        init(onSwipe: @escaping (DeckMove) -> Void) { self.onSwipe = onSwipe }

        func attach(to view: NSView) {
            self.view = view
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                self?.handle(event)
                return event
            }
        }

        func detach() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        private func handle(_ event: NSEvent) {
            guard let window = view?.window, event.window === window else { return }
            // 惯性阶段不算，避免一次滑动连翻几张
            guard event.momentumPhase == [] else { return }
            if event.phase.contains(.began) {
                sumX = 0
                sumY = 0
                fired = false
            }
            guard event.phase.contains(.began) || event.phase.contains(.changed), !fired else { return }
            sumX += event.scrollingDeltaX
            sumY += event.scrollingDeltaY
            if abs(sumX) > 55, abs(sumX) > abs(sumY) * 1.6 {
                fired = true
                onSwipe(sumX < 0 ? .next : .previous)
            }
        }
    }
}
