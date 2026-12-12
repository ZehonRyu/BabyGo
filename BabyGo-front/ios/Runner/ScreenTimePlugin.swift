import Flutter
import FamilyControls
import ManagedSettings
import SwiftUI
import UIKit

/// iOS 执行器：Family Controls + ManagedSettings。
///
/// 设计约束（与产品叙事一致）：
/// - 只能给「本人」的设备上锁，监督方没有远程锁的能力。
/// - iOS 拿不到具体 App 名字/使用明细，只有系统返回的 opaque token，
///   所以「选哪些 App」必须由本人在系统 FamilyActivityPicker 里选。
/// - 规则以「承诺 id -> 选择 token」持久化在系统偏好里，App 重启后 shield 仍生效。
@available(iOS 15.0, *)
final class ScreenTimePlugin: NSObject {
    static let channelName = "com.babygo.app/screen_time"

    private enum StoreKey {
        static let selections = "babygo.screen_time.selections"   // [String: String] commitmentId -> selection JSON
        static let active = "babygo.screen_time.active"           // [Int]
        static let pushToken = "babygo.apns.device_token"         // APNs device token（由 AppDelegate 写入）
    }

    private let store = ManagedSettingsStore()
    private let defaults = UserDefaults.standard
    private let channel: FlutterMethodChannel

    init(messenger: FlutterBinaryMessenger) {
        channel = FlutterMethodChannel(name: Self.channelName, binaryMessenger: messenger)
        super.init()
        channel.setMethodCallHandler { [weak self] call, result in
            guard let self else {
                result(FlutterError(code: "UNAVAILABLE", message: nil, details: nil))
                return
            }
            self.handle(call, result: result)
        }
    }

    static func register(messenger: FlutterBinaryMessenger) {
        _ = ScreenTimePlugin(messenger: messenger)
    }

    private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        let args = call.arguments as? [String: Any] ?? [:]
        switch call.method {
        case "authorizationStatus":
            result(["ok": true, "status": authorizationStatus()])

        case "requestAuthorization":
            requestAuthorization { ok in result(["ok": ok]) }

        case "requestAppSelection":
            requestAppSelection { selection in
                result(["ok": selection != nil, "selection": selection ?? ""])
            }

        case "applyCommitment":
            let id = args["commitment_id"] as? Int ?? -1
            let rules = args["rules"] as? String ?? "{}"
            applyCommitment(id: id, rules: rules) { ok in result(["ok": ok]) }

        case "revokeCommitment":
            let id = args["commitment_id"] as? Int ?? -1
            revokeCommitment(id: id)
            result(["ok": true])

        case "activeCommitments":
            result(["ok": true, "ids": defaults.array(forKey: StoreKey.active) as? [Int] ?? []])

        case "usageMinutes":
            // iOS 不向第三方暴露单 App 使用时长，返回空；聚合统计在业务层用专注记录算。
            result(["ok": true, "minutes": [:] ])

        case "guardAlive":
            // shield 由系统强制执行，App 不在前台同样有效。
            result(["ok": true, "alive": true])

        case "openSettings":
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
            }
            result(["ok": true])

        case "getPushToken":
            // APNs device token 由 AppDelegate 收到后写入本地。未配置时返回空。
            let token = defaults.string(forKey: StoreKey.pushToken) ?? ""
            result(["ok": true, "token": token, "platform": "ios"])

        default:
            result(FlutterMethodNotImplemented)
        }
    }

    // MARK: - 授权

    private func authorizationStatus() -> String {
        switch AuthorizationCenter.shared.authorizationStatus {
        case .approved: return "granted"
        case .denied: return "denied"
        case .notDetermined: return "notDetermined"
        @unknown default: return "notDetermined"
        }
    }

    private func requestAuthorization(completion: @escaping (Bool) -> Void) {
        if authorizationStatus() == "granted" {
            completion(true)
            return
        }
        Task { @MainActor in
            do {
                try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
                completion(true)
            } catch {
                completion(false)
            }
        }
    }

    // MARK: - 选择要限制的 App（系统 picker，纯 UIKit 包装）

    private func requestAppSelection(completion: @escaping (String?) -> Void) {
        guard authorizationStatus() == "granted" else {
            completion(nil)
            return
        }
        Task { @MainActor in
            guard let presenter = Self.topViewController() else {
                completion(nil)
                return
            }
            let controller = FamilySelectionViewController { selection in
                guard let selection else {
                    completion(nil)
                    return
                }
                do {
                    let data = try JSONEncoder().encode(selection)
                    completion(String(data: data, encoding: .utf8))
                } catch {
                    completion(nil)
                }
            }
            let nav = UINavigationController(rootViewController: controller)
            nav.modalPresentationStyle = .pageSheet
            presenter.present(nav, animated: true)
        }
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
        for scene in scenes {
            for window in scene.windows where window.isKeyWindow {
                var top = window.rootViewController
                while let presented = top?.presentedViewController {
                    top = presented
                }
                return top
            }
        }
        return nil
    }

    // MARK: - 规则生效 / 解除

    private func applyCommitment(id: Int, rules: String, completion: @escaping (Bool) -> Void) {
        guard authorizationStatus() == "granted" else {
            completion(false)
            return
        }
        guard let data = rules.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let selectionJSON = obj["family_selection"] as? String,
              let selectionData = selectionJSON.data(using: .utf8),
              let selection = try? JSONDecoder().decode(FamilyActivitySelection.self, from: selectionData)
        else {
            // 没有系统选择 token 时不盲目 shield，避免误锁全部 App。
            completion(false)
            return
        }

        Task { @MainActor in
            store.shield.applications = selection.applicationTokens.isEmpty
                ? nil : selection.applicationTokens
            store.shield.applicationCategories = selection.categoryTokens.isEmpty
                ? nil : .specific(selection.categoryTokens)
            store.shield.webDomains = selection.webDomainTokens.isEmpty
                ? nil : selection.webDomainTokens

            var selections = defaults.dictionary(forKey: StoreKey.selections) as? [String: String] ?? [:]
            selections["\(id)"] = selectionJSON
            defaults.set(selections, forKey: StoreKey.selections)

            var active = defaults.array(forKey: StoreKey.active) as? [Int] ?? []
            if !active.contains(id) { active.append(id) }
            defaults.set(active, forKey: StoreKey.active)
            completion(true)
        }
    }

    private func revokeCommitment(id: Int) {
        var selections = defaults.dictionary(forKey: StoreKey.selections) as? [String: String] ?? [:]
        selections.removeValue(forKey: "\(id)")
        defaults.set(selections, forKey: StoreKey.selections)

        var active = defaults.array(forKey: StoreKey.active) as? [Int] ?? []
        active.removeAll { $0 == id }
        defaults.set(active, forKey: StoreKey.active)

        // 只在没有任何生效承诺时清空 shield，避免误解除别的约定。
        if active.isEmpty {
            Task { @MainActor in
                store.shield.applications = nil
                store.shield.applicationCategories = nil
                store.shield.webDomains = nil
            }
        }
    }
}

/// 用 UIKit 容器包系统 FamilyActivityPicker（SwiftUI 视图），避免 SwiftUI @State 宏。
@available(iOS 15.0, *)
private final class FamilySelectionViewController: UIViewController {
    private let onDone: (FamilyActivitySelection?) -> Void
    private var selection = FamilyActivitySelection()

    init(onDone: @escaping (FamilyActivitySelection?) -> Void) {
        self.onDone = onDone
        super.init(nibName: nil, bundle: nil)
        title = "选择要限制的 App"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() {
        view = UIView()
        view.backgroundColor = .systemBackground

        navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .cancel, target: self, action: #selector(cancel))
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .done, target: self, action: #selector(done))

        let binding = Binding<FamilyActivitySelection>(
            get: { [weak self] in self?.selection ?? FamilyActivitySelection() },
            set: { [weak self] in self?.selection = $0 }
        )
        let host = UIHostingController(rootView: FamilyActivityPicker(selection: binding))
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        host.didMove(toParent: self)
    }

    @objc private func cancel() {
        onDone(nil)
        dismiss(animated: true)
    }

    @objc private func done() {
        onDone(selection)
        dismiss(animated: true)
    }
}
