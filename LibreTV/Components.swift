import SwiftUI
import UIKit
import Combine

// MARK: - 远程图片（带代理回退与缓存）

final class ImageLoader: ObservableObject {
    @Published var image: UIImage?
    @Published var failed = false

    static let cache = NSCache<NSString, UIImage>()

    private var task: URLSessionDataTask?
    private var currentKey: String?

    func load(_ raw: String?) {
        guard let raw = raw, !raw.isEmpty else {
            failed = true
            return
        }
        if let cached = ImageLoader.cache.object(forKey: raw as NSString) {
            image = cached
            return
        }
        guard currentKey != raw else { return }
        currentKey = raw
        task?.cancel()
        failed = false

        guard let direct = URL(string: raw) else {
            failed = true
            return
        }
        fetch(direct, cacheKey: raw, allowProxyFallback: true)
    }

    private func fetch(_ url: URL, cacheKey: String, allowProxyFallback: Bool) {
        task = URLSession.shared.dataTask(with: url) { [weak self] data, response, _ in
            guard let self = self else { return }
            if let data = data, let http = response as? HTTPURLResponse,
               (200..<300).contains(http.statusCode), let image = UIImage(data: data) {
                ImageLoader.cache.setObject(image, forKey: cacheKey as NSString)
                DispatchQueue.main.async { self.image = image }
                return
            }
            if allowProxyFallback {
                DispatchQueue.main.async {
                    self.fetchViaProxy(original: url.absoluteString, cacheKey: cacheKey)
                }
            } else {
                DispatchQueue.main.async { self.failed = true }
            }
        }
        task?.resume()
    }

    private func fetchViaProxy(original: String, cacheKey: String) {
        var components = URLComponents(string: "https://tv.19lab.top/api/proxy")
        components?.queryItems = [URLQueryItem(name: "url", value: original)]
        guard let proxy = components?.url else {
            failed = true
            return
        }
        fetch(proxy, cacheKey: cacheKey, allowProxyFallback: false)
    }
}

struct RemoteImage: View {
    let urlString: String?
    var contentMode: ContentMode = .fill
    @StateObject private var loader = ImageLoader()

    var body: some View {
        ZStack {
            Rectangle().fill(Theme.card2)
            if let image = loader.image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                Image(systemName: "film")
                    .font(.system(size: 22, weight: .light))
                    .foregroundColor(Theme.sub2)
            }
        }
        .clipped()
        .onAppear { loader.load(urlString) }
        .onChange(of: urlString) { newValue in loader.load(newValue) }
    }
}

// MARK: - 通用小部件

struct ChipView: View {
    let title: String
    var isOn: Bool = false

    var body: some View {
        Text(title)
            .font(.system(size: 12, weight: isOn ? .bold : .medium))
            .foregroundColor(isOn ? Color(hex: 0x06121A) : Color(hex: 0xAEB8C8))
            .padding(.horizontal, 15)
            .padding(.vertical, 8)
            .background(
                Group {
                    if isOn {
                        Theme.gradient
                    } else {
                        Color.white.opacity(0.055)
                    }
                }
            )
            .clipShape(Capsule())
            .overlay(
                Capsule().stroke(isOn ? Color.clear : Theme.line, lineWidth: 1)
            )
    }
}

struct SectionHeader: View {
    let title: String
    var action: String? = nil
    var onTap: (() -> Void)? = nil

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(Theme.text)
            Spacer()
            if let action = action {
                Button(action: { onTap?() }) {
                    HStack(spacing: 3) {
                        Text(action)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .font(.system(size: 11))
                    .foregroundColor(Theme.sub)
                }
            }
        }
    }
}

struct RatingBadge: View {
    let rating: String

    var body: some View {
        if rating.isEmpty {
            EmptyView()
        } else {
            Text(rating)
                .font(.system(size: 10, weight: .heavy))
                .foregroundColor(Theme.gold)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Color.black.opacity(0.55))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )
                .cornerRadius(6)
        }
    }
}

struct SourceBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 9, weight: .semibold))
            .foregroundColor(Color(hex: 0xBFE9F5))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Theme.cyan.opacity(0.14))
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(Theme.cyan.opacity(0.35), lineWidth: 1)
            )
            .cornerRadius(5)
    }
}

struct PrimaryActionButton: View {
    let title: String
    var icon: String = "play.fill"
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .bold))
                Text(title)
                    .font(.system(size: 14, weight: .bold))
            }
            .foregroundColor(Color(hex: 0x05121A))
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(Theme.gradient)
            .cornerRadius(13)
            .shadow(color: Theme.cyan.opacity(0.35), radius: 14, x: 0, y: 8)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct GhostIconButton: View {
    let icon: String
    var tint: Color = Theme.text
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(tint)
                .frame(width: 46, height: 46)
                .background(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 13)
                        .stroke(Theme.line, lineWidth: 1)
                )
                .cornerRadius(13)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - 海报卡片

struct PosterCard: View {
    let title: String
    let subtitle: String
    let cover: String?
    var rating: String = ""
    var tag: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                RemoteImage(urlString: cover)
                    .aspectRatio(2.0 / 3.0, contentMode: .fit)
                    .cornerRadius(13)
                if !rating.isEmpty {
                    RatingBadge(rating: rating)
                        .padding(7)
                }
                if let tag = tag {
                    VStack {
                        HStack {
                            Spacer()
                            Text(tag)
                                .font(.system(size: 8, weight: .heavy))
                                .foregroundColor(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 3)
                                .background(Theme.cyan.opacity(0.85))
                                .cornerRadius(5)
                        }
                        Spacer()
                    }
                    .padding(6)
                }
            }
            .shadow(color: Color.black.opacity(0.55), radius: 14, x: 0, y: 10)

            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Theme.text)
                .lineLimit(1)
                .padding(.top, 8)
            Text(subtitle)
                .font(.system(size: 10))
                .foregroundColor(Theme.sub2)
                .lineLimit(1)
                .padding(.top, 2)
        }
    }
}

// MARK: - 状态视图

struct LoadingStateView: View {
    var text: String = "加载中..."

    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: Theme.cyan))
            Text(text)
                .font(.system(size: 12))
                .foregroundColor(Theme.sub)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 50)
    }
}

struct MessageStateView: View {
    let icon: String
    let title: String
    var message: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 30, weight: .light))
                .foregroundColor(Theme.sub2)
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Theme.text)
            if let message = message {
                Text(message)
                    .font(.system(size: 12))
                    .foregroundColor(Theme.sub)
                    .multilineTextAlignment(.center)
            }
            if let actionTitle = actionTitle {
                Button(action: { action?() }) {
                    Text(actionTitle)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Theme.cyan)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Theme.cyan.opacity(0.12))
                        .cornerRadius(10)
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 46)
        .padding(.horizontal, 30)
    }
}
