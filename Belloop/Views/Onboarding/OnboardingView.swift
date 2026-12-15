import SwiftUI

// MARK: - First-launch guide
// three pages shown once, the first time the app opens (ContentView decides when).
// it only explains: the camera and notification permissions are asked later, when they're needed
struct OnboardingView: View {
    let onFinish: () -> Void

    @State private var current = 0
    @AccessibilityFocusState private var focusedTitle: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let pages = OnboardingPage.all
    private var isLastPage: Bool { current == pages.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $current) {
                ForEach(pages) { page in
                    OnboardingPageView(page: page, isCurrent: page.id == current, focusedTitle: $focusedTitle)
                        .tag(page.id)
                }
            }
            // our own dots below: the system ones are white and can't use the accent colour
            .tabViewStyle(.page(indexDisplayMode: .never))

            controls
                .frame(maxWidth: 500)   // on iPad the button would be as wide as the screen
                .padding(.horizontal, 24)
                .padding(.top, 16)
                .padding(.bottom, 8)
        }
        .background(Color(.systemBackground))
    }

    private var controls: some View {
        VStack(spacing: 16) {
            dots

            Button(action: next) {
                Text(isLastPage ? "Get started" : "Next")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)

            // hidden and not removed on the last page, so the button above stays where it is
            Button("Skip", action: onFinish)
                .frame(minHeight: 44)
                .opacity(isLastPage ? 0 : 1)
                .disabled(isLastPage)
                .accessibilityHidden(isLastPage)
        }
    }

    private var dots: some View {
        HStack(spacing: 8) {
            ForEach(pages) { page in
                Circle()
                    .fill(page.id == current ? Color.accentColor : Color(.tertiaryLabel))
                    .frame(width: 8, height: 8)
            }
        }
        // VoiceOver reads "1 of 3", and a swipe up or down changes page
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(current + 1) of \(pages.count)"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: go(to: current + 1, movingFocus: false)
            case .decrement: go(to: current - 1, movingFocus: false)
            @unknown default: break
            }
        }
    }

    private func next() {
        if isLastPage { onFinish() } else { go(to: current + 1, movingFocus: true) }
    }

    private func go(to page: Int, movingFocus: Bool) {
        guard pages.indices.contains(page) else { return }
        withAnimation(reduceMotion ? nil : .default) { current = page }
        guard movingFocus else { return }
        // after Next, VoiceOver stayed on the button and never read the new page:
        // send it to the title once the page has finished sliding in
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            focusedTitle = page
        }
    }
}

// MARK: - What the pages say
private struct OnboardingPage: Identifiable {
    // if a symbol doesn't draw well on a real iPhone, switch that page to .bounce
    enum Effect { case drawOn, bounce }

    let id: Int
    let symbol: String
    let effect: Effect
    let title: LocalizedStringKey
    let text: LocalizedStringKey

    // the same symbols as Settings > How to Use
    static let all = [
        OnboardingPage(id: 0, symbol: "barcode.viewfinder", effect: .drawOn, title: "Scan what you buy",
                       text: "Point the camera at a package. Belloop reads the barcode and the expiry date in one go."),
        OnboardingPage(id: 1, symbol: "bell.badge", effect: .drawOn, title: "Get reminded in time",
                       text: "At 9 in the morning, a few days before something expires. You choose how many."),
        OnboardingPage(id: 2, symbol: "fork.knife", effect: .drawOn, title: "Cook it before it goes off",
                       text: "Real recipes that use what's about to expire, together with what else is in your pantry."),
    ]
}

// MARK: - One page
private struct OnboardingPageView: View {
    let page: OnboardingPage
    let isCurrent: Bool
    var focusedTitle: AccessibilityFocusState<Int?>.Binding

    // after Next the page is still sliding in, and without this wait the symbol was
    // complete before it came into view. the text doesn't wait
    private static let symbolDelay: Duration = .milliseconds(150)

    @State private var textAppeared = false
    @State private var symbolAppeared = false
    @State private var hasPlayed = false
    // 300 pt at the standard text size, wider when the text gets bigger
    @ScaledMetric(relativeTo: .body) private var textWidth: CGFloat = 300
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var showsText: Bool { textAppeared || reduceMotion }
    private var showsSymbol: Bool { symbolAppeared || reduceMotion }

    var body: some View {
        // centred when it fits, scrolls when it doesn't (large text, iPhone on its side)
        GeometryReader { proxy in
            ScrollView {
                content
                    .frame(maxWidth: 500)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .task(id: isCurrent) {
            if isCurrent {
                if page.id == 0, !hasPlayed {
                    // the app has just opened: started right away, the symbol was already
                    // drawn by the time anyone could see it. here text and symbol start together
                    try? await Task.sleep(for: .milliseconds(300))
                    if Task.isCancelled { return }
                    textAppeared = true
                } else {
                    textAppeared = true
                    try? await Task.sleep(for: Self.symbolDelay)
                    if Task.isCancelled { return }
                }
                hasPlayed = true
                symbolAppeared = true
            } else {
                // get ready to play again, but only once the page has slid out of sight
                try? await Task.sleep(for: .milliseconds(600))
                if Task.isCancelled { return }
                textAppeared = false
                symbolAppeared = false
            }
        }
    }

    private var content: some View {
        VStack(spacing: 16) {
            symbol
                .font(.system(size: 96))
                .foregroundStyle(Color.accentColor)
                .frame(width: 200, height: 200)
                .background(Color.accentColor.opacity(0.12), in: .circle)
                .padding(.bottom, 16)
                .accessibilityHidden(true)

            Group {
                Text(page.title)
                    .font(.title.bold())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused(focusedTitle, equals: page.id)
                Text(page.text)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: textWidth)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .opacity(showsText ? 1 : 0)
            .animation(reduceMotion ? nil : .easeIn(duration: 0.25), value: showsText)
        }
    }

    @ViewBuilder
    private var symbol: some View {
        let image = Image(systemName: page.symbol)
        if reduceMotion {
            image
        } else {
            switch page.effect {
            // Draw On works backwards from how it sounds: the symbol is hidden while the
            // effect is active, and draws itself when it stops being active
            case .drawOn: image.symbolEffect(.drawOn, options: .speed(2), isActive: !showsSymbol)
            case .bounce: image.symbolEffect(.bounce, options: .speed(2), value: showsSymbol)
            }
        }
    }
}

#Preview {
    OnboardingView {}
}
