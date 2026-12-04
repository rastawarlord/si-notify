#!/usr/bin/env python3
"""The app's words in Simplified Chinese, and the string catalogs made from them.

    python3 scripts/strings.py            write Localizable.xcstrings and InfoPlist.xcstrings
    python3 scripts/strings.py --check    fail if the catalogs differ from this file (runs anywhere)
    python3 scripts/strings.py --audit    Mac with Xcode: fail if the Swift code has text that is not
                                          translated here, or this file has text the code no longer uses

English is the language of the code, so the English text is the key. After adding or changing text in
the app, add its Chinese below, run this script, then run it with --audit.

Rules for the Chinese: Simplified; button names quoted in a sentence must match that button's own
translation; no space between sentences; brand names, commands and addresses stay as they are.
Placeholders (%@ text, %lld whole number) must appear in the same order as in English.
"""

import glob
import json
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCES = os.path.join(ROOT, "Sources", "SINotify")

# Shown the same in every language.
SAME = {"SI Notify", "%lld"}

ZH = {
    # Words used on many screens
    "Home": "首页", "Messages": "消息", "Settings": "设置", "Server": "服务器", "Address": "地址",
    "Connect": "连接", "Connection": "连接方式", "Cancel": "取消", "Done": "完成", "Select": "选择",
    "Save": "保存", "Delete": "删除", "Archive": "归档", "Trash": "废纸篓", "Alerts": "通知",
    "About": "关于", "Version": "版本", "Unknown": "未知", "Unread": "未读", "unread": "未读",
    "On": "开", "Off": "关闭",

    # Connection and setup
    "Secure (https)": "安全（https）", "Unsecured (http)": "不安全（http）",
    "Secure connection (https)": "安全连接（https）",
    "This connection is not secure and can't be trusted. Others on the network can read or change your pairing code and messages.":
        "此连接不安全，不可信任。网络上的其他人可以读取或篡改你的配对码和消息。",
    "Not secure. This connection can't be trusted.": "不安全。此连接不可信任。",
    "Not secure": "不安全", "Unsecure connection": "不安全的连接", "Connect anyway": "仍要连接",
    "Server address": "服务器地址", "Pairing code": "配对码",
    "Choose https or http, then enter your SI Notify server's address and pairing code.":
        "选择 https 或 http，然后输入你的 SI Notify 服务器地址和配对码。",
    "Enter a server address that uses http or https.": "请输入使用 http 或 https 的服务器地址。",
    "Enter the pairing code.": "请输入配对码。",
    "Notifications: asked only when you tap Send test alert in Settings. Used to show alerts.":
        "通知：仅当你在“设置”中轻点“发送测试通知”时询问。用于显示通知。",
    "Local network: asked only if your server is on your home network. Used to reach that server.":
        "本地网络：仅当服务器在你的家庭网络中时询问。用于访问该服务器。",
    "Permissions": "权限",
    "SI Notify asks for nothing else. You can change these at any time in the Settings app.":
        "SI Notify 不会要求其他权限。你可以随时在系统“设置”中更改。",

    # Home
    "Connections": "已连接的工具", "Server status": "服务器状态", "Opens Messages": "打开“消息”",
    "A bubble appears here when a tool first sends with its name.": "当某个工具首次以自己的名称发送时，这里会出现一个气泡。",
    "Automatic checks are paused until then. To lift the block sooner, run npm run unlock in the server folder.":
        "在此之前自动检查已暂停。若要提前解除封锁，请在服务器文件夹中运行 npm run unlock。",
    "Automatic checks are paused. Pull down to try once more, or choose Forget server and code in Settings to enter the code again.":
        "自动检查已暂停。下拉再试一次，或在“设置”中选择“忘记服务器和配对码”后重新输入。",
    "Under Server in Settings, enter your server's https address, or choose Unsecured if it only uses http.":
        "请在“设置”的“服务器”中输入服务器的 https 地址；如果它只支持 http，请选择“不安全”。",
    "%@ · staying awake": "%@ · 保持唤醒", "Computer": "电脑", "Tunnel": "隧道",
    "Last checked": "上次检查", "Last reached": "上次连通", "Connecting…": "正在连接…", "Connected": "已连接",
    "Check history": "检查记录",
    "no traffic": "无流量", "light traffic": "流量较少", "busy": "繁忙", "heavy traffic": "流量很大",
    "Up": "正常", "Starting": "正在启动", "Down": "中断",

    # Connection bubbles
    "Working": "工作中", "Waiting": "等待中", "Error": "错误", "OK": "正常", "Offline": "离线",
    "15 min": "15 分钟", "30 min": "30 分钟", "1 hour": "1 小时", "4 hours": "4 小时",

    # Check history
    "Checks": "检查记录", "Day": "日期", "No checks on this day.": "这一天没有检查记录。", "Failed": "失败",
    "1 check": "1 次检查", "%lld checks": "%lld 次检查", "%@, %lld failed": "%@，%lld 次失败",
    "The app checks while it is open. This device keeps %lld days.": "应用打开时会进行检查。本设备保留 %lld 天的记录。",

    # Messages
    "No messages.": "暂无消息。", "No messages match.": "没有匹配的消息。", "Pinned": "已置顶",
    "Select all": "全选", "Acknowledge": "确认", "Share": "分享", "Copy": "拷贝", "More actions": "更多操作",
    "Copied 1 message": "已拷贝 1 条消息", "Copied %lld messages": "已拷贝 %lld 条消息", "Show": "显示",
    "Acknowledge all": "全部确认", "Acknowledge shown": "确认所示", "Clear all": "全部清除",
    "Clear shown": "清除所示", "Showing %lld of %lld": "显示 %lld / %lld 条", "Clear filters": "清除筛选",
    "Pin": "置顶", "Unpin": "取消置顶", "Pin message": "置顶消息",
    "Unpin message": "取消置顶消息", "Archive message": "归档消息", "Delete message": "删除消息",
    "Mute %@": "将 %@ 静音", "Unmute %@": "取消 %@ 的静音", "Undo": "撤销", "%lld selected": "已选 %lld 条",
    "Sent without encryption": "发送时未加密",
    "Silent: muted sender": "静默：发送方已静音", "Silent: quiet hours": "静默：勿扰时段",

    # Search and filter
    "Search messages": "搜索消息", "Clear search": "清除搜索", "Filter": "筛选", "Unread only": "仅未读",
    "Sender": "发送方", "All senders": "所有发送方",

    # Clearing, deleting and undo
    "Warning: unread messages": "警告：有未读消息", "Warning: pinned messages": "警告：有置顶消息",
    "Clear the messages shown?": "清除所显示的消息？", "Clear all messages?": "清除所有消息？",
    "The selected message moves": "所选消息将移至", "The %lld selected messages move": "所选的 %lld 条消息将移至",
    "The message shown moves": "所显示的消息将移至", "The %lld messages shown move": "所显示的 %lld 条消息将移至",
    "All other messages move": "其他所有消息将移至", "All messages move": "所有消息将移至",
    "%@ to Trash. You can restore it for %lld days.": "%@废纸篓。%lld 天内可以恢复。",
    "%@ to Trash. You can restore them for %lld days.": "%@废纸篓。%lld 天内可以恢复。",
    "This server has no Trash. The messages are deleted forever and you can never get them back.":
        "此服务器没有废纸篓。消息将被永久删除，无法找回。",
    "You haven't read 1 message.": "你有 1 条消息未读。", "You haven't read %lld messages.": "你有 %lld 条消息未读。",
    "1 is pinned.": "其中 1 条已置顶。", "%lld are pinned.": "其中 %lld 条已置顶。",
    "1 pinned message stays.": "1 条置顶消息会保留。", "%lld pinned messages stay.": "%lld 条置顶消息会保留。",
    "Delete, including unread": "删除（含未读）", "Clear shown, including unread": "清除所示（含未读）",
    "Clear all, including unread": "全部清除（含未读）", "Delete, including pinned": "删除（含置顶）",
    "Clear shown, including pinned": "清除所示（含置顶）", "Clear all, including pinned": "全部清除（含置顶）",
    "1 message moved to %@": "1 条消息已移至%@", "%lld messages moved to %@": "%lld 条消息已移至%@",
    "No more pins: %lld not pinned.": "置顶数量已达上限：%lld 条未置顶。",
    "The inbox is full. %lld moved to Trash.": "收件箱已满。%lld 条已移至废纸篓。",
    "The archive is full. %lld stayed in Messages.": "归档已满。%lld 条仍留在“消息”中。",
    "The inbox is full. %lld stayed in Archive.": "收件箱已满。%lld 条仍留在归档中。",
    "The inbox is full. %lld stayed in Trash.": "收件箱已满。%lld 条仍留在废纸篓中。",

    # Trash and archive screens
    "Trash is empty.": "废纸篓是空的。", "Archive is empty.": "归档是空的。",
    "Kept %lld days, then deleted forever.": "保留 %lld 天，之后永久删除。",
    "Kept until you delete them.": "一直保留，直到你删除。",
    "Restore": "恢复", "Restore all": "全部恢复",
    "Restore shown": "恢复所示", "Delete forever": "永久删除",
    "Empty Trash": "清空废纸篓", "Delete all": "全部删除", "Delete shown forever": "永久删除所示",
    "Delete shown": "删除所示", "Delete forever?": "永久删除？", "Move to Trash?": "移至废纸篓？",
    "Delete 1 message forever? This cannot be undone.": "永久删除 1 条消息？此操作无法撤销。",
    "Delete %lld messages forever? This cannot be undone.": "永久删除 %lld 条消息？此操作无法撤销。",
    "This message moves to Trash for %lld days.": "这条消息将移至废纸篓，保留 %lld 天。",
    "These %lld messages move to Trash for %lld days.": "这 %lld 条消息将移至废纸篓，保留 %lld 天。",
    "1 day left": "剩余 1 天", "%lld days left": "剩余 %lld 天",

    # Mute and quiet hours
    "Mute & Quiet": "静音与勿扰", "Mute & quiet hours": "静音与勿扰时段", "Quiet hours": "勿扰时段",
    "From": "开始", "Until": "结束", "Save quiet hours": "保存勿扰时段",
    "During quiet hours only errors notify. Times follow this device's time zone.":
        "勿扰时段内只有错误会发出通知。时间按本设备的时区计算。",
    "Senders appear here once they have reported in.": "发送方上报后会显示在这里。",
    "Muted senders": "已静音的发送方",
    "A muted sender's messages arrive without a notification. This works for notifications your server sends, which today means the web app on your Home Screen.":
        "已静音发送方的消息会送达，但不发通知。此设置作用于服务器发出的通知，目前即主屏幕上的网页应用。",
    "%@ is muted. Its messages arrive without a notification.": "%@ 已静音。它的消息送达时不会发出通知。",
    "Quiet hours need different start and end times.": "勿扰时段的开始和结束时间不能相同。",

    # Settings
    "Display & Accessibility": "显示与辅助功能", "Show offline after": "多久后显示离线",
    "A bubble fades when its tool hasn't reported for this long.": "工具超过这段时间未上报时，气泡会变淡。",
    "Send test alert": "发送测试通知", "Open notification settings": "打开通知设置", "Test alert": "测试通知",
    "SI Notify test": "SI Notify 测试", "Test alert sent. It appears in a few seconds.": "测试通知已发送，几秒后出现。",
    "Notifications are off for SI Notify.": "SI Notify 的通知已关闭。",
    "The first time, iOS asks you to allow notifications.": "首次使用时，iOS 会请求你允许通知。",
    "Change address": "更改地址", "Forget server and code": "忘记服务器和配对码",
    "Replace address?": "更换地址？", "Replace": "更换", "Replace address": "更换地址",
    "The server restarts its tunnel. This app follows. Anything else using the old address needs the new one.":
        "服务器将重启隧道，本应用会自动跟随。其他使用旧地址的程序需要改用新地址。",
    "Address not changed": "地址未更改", "Your pairing code is kept and sent to this address.": "配对码会保留，并发送到此地址。",
    "Follow address changes": "跟随地址变化", "Search now": "立即查找", "Address finder": "地址查找",
    "Your server posts its address, encrypted, to a public message service (ntfy.sh unless the server is set otherwise). Only your server and this app can read it.":
        "服务器会将其地址加密后发布到公共消息服务（默认为 ntfy.sh，除非服务器另行设置）。只有你的服务器和本应用能够读取。",
    "Looking for a new address…": "正在查找新地址…", "No new address found.": "未找到新地址。",
    "Waiting for the new address…": "正在等待新地址…",
    "The finder setting wasn't changed. %@": "地址查找设置未更改。%@",
    "No new address was made. %@": "未生成新地址。%@",

    # Feedback
    "Feedback": "反馈", "Report a bug": "报告问题", "Request a feature": "功能建议",
    "Opens GitHub in your browser. Anyone with a free GitHub account can send feedback, and it is public. Only the app and iOS versions are filled in for you.":
        "将在浏览器中打开 GitHub。任何拥有免费 GitHub 账户的人都可以提交反馈，反馈内容是公开的。只会自动填写应用和 iOS 版本。",

    # Display and accessibility
    "Display": "显示", "Preview": "预览", "Text": "文字", "Colors": "颜色", "Reset to defaults": "恢复默认设置",
    "Build finished": "构建完成", "The app built with no errors.": "应用构建成功，没有错误。",
    "Today at 2:15 PM": "今天 下午2:15", "Text size": "文字大小", "Font": "字体", "Bold text": "粗体文本",
    "Appearance": "外观", "Accent color": "强调色", "High contrast text": "高对比度文字",
    "Symbols on status dots": "状态圆点上显示符号", "Color-blind friendly colors": "色盲友好配色",
    "Reduce motion": "减弱动态效果", "Vision and motion": "视觉与动态",
    "Reduce motion is also on whenever it is on in your iPhone's settings.": "如果 iPhone 系统设置中开启了减弱动态效果，这里也会生效。",
    "Match iPhone": "跟随 iPhone", "Small": "小", "Medium": "中", "Large": "大", "Extra large": "特大",
    "Huge": "超大", "Largest": "最大", "Standard": "标准", "Rounded": "圆体", "Serif": "衬线",
    "Monospaced": "等宽", "Blue": "蓝色", "Purple": "紫色", "Pink": "粉色", "Orange": "橙色", "Teal": "青色",
    "Yellow": "黄色", "Dark": "深色", "Light": "浅色", "System": "跟随系统",

    # About
    "SI Notify, short for Super Intelligence Notifications, shows notifications and status from your AI assistants, agents and scripts.":
        "SI Notify 是 Super Intelligence Notifications（超级智能通知）的简称，用于显示来自你的 AI 助手、智能体和脚本的通知与状态。",
    "Status colors": "状态颜色",
    "Green: OK or working. Yellow: waiting for you. Red: error. A faded bubble means it hasn't been heard from.":
        "绿色：正常或工作中。黄色：等待你处理。红色：错误。气泡变淡表示一段时间没有消息。",
    "1. On the computer that runs your SI Notify server, start it:": "1. 在运行 SI Notify 服务器的电脑上启动服务器：",
    "2. Give it a secure address with a tunnel:": "2. 用隧道为它提供安全地址：",
    "3. Enter the https address it prints, and your pairing code, in this app. Tap Connect.":
        "3. 在本应用中输入它打印出的 https 地址和你的配对码，然后轻点“连接”。",
    "Secure connection (recommended)": "安全连接（推荐）",
    "The address of a quick tunnel changes each time the tunnel restarts.": "快速隧道的地址在每次重启后都会改变。",
    "1. Start the server with home network access:": "1. 启动服务器并允许家庭网络访问：",
    "2. Choose Unsecured (http), then enter the address the server prints, for example 192.168.1.20:8787, and your pairing code.":
        "2. 选择“不安全（http）”，然后输入服务器打印出的地址（例如 192.168.1.20:8787）和你的配对码。",
    "3. Choose Connect anyway.": "3. 选择“仍要连接”。",
    "Unsecured connection": "不安全连接", "The risk": "风险",
    "Use an unsecured connection only on a network you trust. Never use it on public or shared Wi-Fi. To switch between https and http, or to change the address, use Server in Settings.":
        "仅在你信任的网络中使用不安全连接。切勿在公共或共享 Wi-Fi 上使用。要在 https 与 http 之间切换或更改地址，请使用“设置”中的“服务器”。",
    "Start with your computer": "随电脑启动",
    "So the server and its tunnel come back after a restart, run this once in the server folder:":
        "要让服务器和隧道在重启后自动恢复，请在服务器文件夹中运行一次：",
    "Then turn on Follow address changes in Settings, so this app can find the new tunnel address.":
        "然后在“设置”中打开“跟随地址变化”，让本应用能找到新的隧道地址。",
    "Wrong pairing codes": "配对码错误",
    "After 5 wrong tries from one address, your server blocks that address for 5 hours. To lift the block sooner, run this in the server folder:":
        "同一地址输错 5 次后，服务器会封锁该地址 5 小时。若要提前解除，请在服务器文件夹中运行：",
    "Connect your AI tools": "连接你的 AI 工具",
    "Tools report to your SI Notify server. It includes a sender for AI assistants, agents and scripts on Mac, Windows and Linux. In the server folder, this prints the setup for apps that accept MCP servers:":
        "各种工具向你的 SI Notify 服务器上报。服务器附带一个发送程序，适用于 Mac、Windows 和 Linux 上的 AI 助手、智能体和脚本。在服务器文件夹中运行下面的命令，可打印支持 MCP 服务器的应用所需配置：",
    "The server's README lists the other tools and how to send with a web request.": "服务器的 README 列出了其他工具以及如何用网络请求发送。",
    "Pins, archive and mute": "置顶、归档与静音",
    "Pinned messages stay at the top and Clear all leaves them. Archived messages are kept on your server until you delete them. Muted senders and quiet hours stop notifications; the messages still arrive, and during quiet hours errors still notify.":
        "置顶消息固定在顶部，“全部清除”不会清除它们。归档消息保存在你的服务器上，直到你删除。静音发送方和勿扰时段只是停止通知，消息仍会送达；勿扰时段内错误仍会通知。",
    "Deleted messages": "已删除的消息",
    "Cleared and deleted messages go to Trash on your server for %lld days. There you can restore them, or delete them forever.":
        "清除和删除的消息会在服务器的废纸篓中保留 %lld 天。你可以在那里恢复它们，或永久删除。",
    "Links": "链接",
    "Links in messages open when you tap them, from any sender and with any protocol. SI Notify does not check them.":
        "消息中的链接轻点即打开，不限发送方和协议。SI Notify 不会检查链接。",
    "Your information": "你的信息",
    "The app connects to the server address you enter. Your pairing code is kept in this device's Keychain. There are no ads.":
        "本应用只连接你输入的服务器地址。配对码保存在本设备的钥匙串中。没有广告。",

    # Errors
    "Wrong pairing code, or the server refused it. After 5 wrong tries the server blocks this address for 5 hours.":
        "配对码错误，或被服务器拒绝。输错 5 次后服务器会封锁此地址 5 小时。",
    "Server returned HTTP %lld.": "服务器返回 HTTP %lld。",
    "Too many wrong pairing codes. The server blocks this address until %@.": "配对码错误次数过多。服务器将封锁此地址至 %@。",
    "Secure connection failed (TLS error). This address didn't answer with https.": "安全连接失败（TLS 错误）。该地址未以 https 响应。",
    "The server's https certificate isn't trusted.": "服务器的 https 证书不受信任。",
}

# Text iOS itself shows, from Info.plist.
PLIST = {
    "NSLocalNetworkUsageDescription": (
        "SI Notify uses your local network only to reach your SI Notify server when it is on your home network.",
        "仅当服务器位于你的家庭网络中时，SI Notify 才会使用本地网络访问它。"),
}


def unit(text):
    return {"stringUnit": {"state": "translated", "value": text}}


def catalogs():
    words = {}
    for key in sorted(set(ZH) | SAME):
        words[key] = ({"shouldTranslate": False} if key in SAME
                      else {"localizations": {"zh-Hans": unit(ZH[key])}})
    plist = {key: {"extractionState": "manual", "localizations": {"en": unit(en), "zh-Hans": unit(zh)}}
             for key, (en, zh) in PLIST.items()}
    return {"Localizable.xcstrings": words, "InfoPlist.xcstrings": plist}


def rendered():
    for name, strings in catalogs().items():
        document = {"sourceLanguage": "en", "strings": strings, "version": "1.0"}
        yield os.path.join(SOURCES, name), json.dumps(document, ensure_ascii=False, indent=2, sort_keys=True,
                                                     separators=(",", " : ")) + "\n"


def placeholders(text):
    return re.findall(r"%(?:\d+\$)?(?:@|lld|d|f)", text)


def used_by_the_code():
    """Every translatable key the compiler finds in the Swift sources."""
    with tempfile.TemporaryDirectory() as out:
        sources = sorted(glob.glob(os.path.join(SOURCES, "*.swift")))
        command = ["xcrun", "-sdk", "iphonesimulator", "swiftc", "-c", "-module-name", "SINotify",
                   "-target", "x86_64-apple-ios17.0-simulator", "-emit-localized-strings",
                   "-emit-localized-strings-path", out] + sources
        subprocess.run(command, cwd=out, check=True)
        keys = set()
        for path in glob.glob(os.path.join(out, "*.stringsdata")):
            with open(path) as f:
                for entries in json.load(f).get("tables", {}).values():
                    keys.update(entry["key"] for entry in entries)
        return keys


def problems(audit):
    found = ["placeholders differ: " + key for key, zh in ZH.items() if placeholders(key) != placeholders(zh)]
    if audit:
        used = used_by_the_code()
        found += ["no Chinese for: " + key for key in sorted(used - set(ZH) - SAME)]
        found += ["not used by the code: " + key for key in sorted(set(ZH) - used)]
    return found


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else ""
    found = problems(mode == "--audit")
    for path, text in rendered():
        if mode:
            current = open(path, encoding="utf-8").read() if os.path.exists(path) else ""
            if current != text:
                found.append("out of date, run scripts/strings.py: " + os.path.basename(path))
        else:
            with open(path, "w", encoding="utf-8") as f:
                f.write(text)
    if found:
        sys.exit("\n".join(found))
    print("{} translations, {}".format(len(ZH), "checked" if mode else "written"))


if __name__ == "__main__":
    main()
