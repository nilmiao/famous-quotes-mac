import QuoteKit
import SwiftUI

/// 设置面板。⌘, 打开的设置窗口和菜单栏弹窗里的齿轮用的是同一个视图。
///
/// 每一节拆成独立的小视图，各自只依赖自己用到的状态，改起来也互不牵连。
struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    /// 菜单栏弹窗里空间小，用紧凑排版。
    var compact = false

    var body: some View {
        Form {
            AnyView(DisplaySection())
            AnyView(LaunchSection())
            AnyView(DesktopCardSection(compact: compact))
            AnyView(RotationSection(compact: compact))
        }
        .formStyle(.grouped)
        .frame(width: compact ? nil : 460)
        .onAppear { settings.refreshLoginItem() }
    }
}

private func settingsHint(_ text: String) -> some View {
    Text(text)
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
}

private struct DisplaySection: View {
    @EnvironmentObject private var store: QuoteStore
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        Section("显示") {
            Toggle("在菜单栏显示图标", isOn: $settings.showMenuBarIcon)
                .disabled(!settings.showDockIcon)
            Toggle("在程序坞显示图标", isOn: $settings.showDockIcon)
                .disabled(!settings.showMenuBarIcon)
            if !settings.showMenuBarIcon || !settings.showDockIcon {
                settingsHint(settings.showMenuBarIcon
                             ? "程序坞图标已隐藏，从菜单栏图标进入应用。"
                             : "菜单栏图标已隐藏，从程序坞或「应用程序」打开。两者至少保留一个。")
            }
            Picker("外观", selection: $settings.appearance) {
                ForEach(AppAppearance.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            Picker("大字语言", selection: $store.chineseFirst) {
                Text("中文").tag(true)
                Text("English").tag(false)
            }
        }
    }
}

private struct LaunchSection: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        Section("启动") {
            switch settings.launchAtLogin {
            case .unavailable(let reason):
                Toggle("登录时启动", isOn: .constant(false)).disabled(true)
                settingsHint(reason)
            case .needsApproval:
                Toggle("登录时启动", isOn: Binding(get: { true }, set: { settings.setLaunchAtLogin($0) }))
                HStack {
                    settingsHint("需要在系统设置的「登录项」里允许一次。")
                    Spacer()
                    Button("打开登录项") { settings.openLoginItemsSettings() }
                        .controlSize(.small)
                }
            case .on, .off:
                Toggle("登录时启动", isOn: Binding(get: { settings.launchAtLogin == .on },
                                               set: { settings.setLaunchAtLogin($0) }))
            }
        }
    }
}

private struct DesktopCardSection: View {
    @EnvironmentObject private var settings: AppSettings
    let compact: Bool

    var body: some View {
        Section("桌面卡片") {
            Toggle("在桌面显示卡片", isOn: $settings.showDesktopCard)
            Picker("尺寸", selection: $settings.desktopCardSize) {
                ForEach(DesktopCardSize.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .disabled(!settings.showDesktopCard)
            if !compact {
                settingsHint("卡片压在所有窗口下面、每个桌面空间都显示。拖动可移动位置，双击打开这一句，右键可翻页、收藏、换尺寸。")
            }
        }
    }
}

private struct RotationSection: View {
    @EnvironmentObject private var store: QuoteStore
    @EnvironmentObject private var settings: AppSettings
    let compact: Bool

    var body: some View {
        Section("轮换（桌面卡片与系统小组件共用）") {
            Toggle("只轮换收藏的语录", isOn: $settings.widgetFavoritesOnly)
            if settings.widgetFavoritesOnly && store.favorites.isEmpty {
                settingsHint("还没有收藏，会先轮换全部语录。")
            }
            Picker("更换频率", selection: $settings.widgetInterval) {
                ForEach(WidgetSchedule.intervals, id: \.self) { minutes in
                    Text(WidgetSchedule.intervalLabel(minutes)).tag(minutes)
                }
            }
            Toggle("显示人物照片", isOn: $settings.widgetShowPortrait)
            if !compact {
                settingsHint("系统小组件需要开发者证书签名才会出现在小组件库里，目前用的是桌面卡片。")
            }
        }
    }
}
