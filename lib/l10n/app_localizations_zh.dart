// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get about => '关于';

  @override
  String get all => '全部';

  @override
  String get app => '应用';

  @override
  String get appId => '应用 ID';

  @override
  String get appIntroduction => '应用介绍';

  @override
  String get appType => '应用类型';

  @override
  String get appStoreLoadFailed => '加载应用商店失败';

  @override
  String get back => '返回';

  @override
  String get backToSearchHistory => '返回搜索历史';

  @override
  String get cancel => '取消';

  @override
  String get changeLog => '更新日志';

  @override
  String get changeLogLoadFailed => '无法加载更新日志';

  @override
  String get checkForUpdates => '检查更新';

  @override
  String get appUpdateChannel => '应用更新通道';

  @override
  String get engineUpdateChannel => '内核更新通道';

  @override
  String get updateChannelStable => '正式版';

  @override
  String get updateChannelPreview => '预览版';

  @override
  String get checkingForUpdates => '正在检查...';

  @override
  String get clearKeyLog => '清空日志';

  @override
  String get clearSearchHistory => '清除搜索历史';

  @override
  String get close => '关闭';

  @override
  String get collapseFilters => '收起筛选';

  @override
  String get confirm => '确定';

  @override
  String get copyKeyLog => '复制日志';

  @override
  String get currentPlatformUpdateUnsupported => '当前平台暂不支持应用内更新';

  @override
  String get currentVersion => '当前版本';

  @override
  String get darkMode => '深色模式';

  @override
  String get darkModeFollowSystem => '深色跟随系统';

  @override
  String get darkModeSettings => '深色设置';

  @override
  String get debug => '调试';

  @override
  String get delete => '删除';

  @override
  String get deleteFailed => '删除失败';

  @override
  String deleteFileQuestion(String name) {
    return '删除 $name？';
  }

  @override
  String get deleteFileWarning => '将会同步删除文件！';

  @override
  String get defaultSort => '默认排序';

  @override
  String get description => '描述';

  @override
  String get details => '查看详情';

  @override
  String get directionalKeys => '方向键';

  @override
  String get directionalJoystick => '方向摇杆';

  @override
  String get downloadAndRun => '下载并运行';

  @override
  String get downloadCompleteOpening => '下载完成，正在打开';

  @override
  String get downloadFailed => '下载失败';

  @override
  String downloadCount(int count) {
    return '$count 次下载';
  }

  @override
  String get downloadNotificationDescription => '开启通知后，下载进度会显示在通知栏';

  @override
  String get downloadedOpening => '已下载，正在打开';

  @override
  String get downloading => '正在下载';

  @override
  String downloadingProgress(int percent) {
    return '正在下载 $percent%';
  }

  @override
  String get emulatorSettings => '模拟器设置';

  @override
  String get emptyStore => '暂无内容';

  @override
  String get engineRestoreBundled => '恢复内置内核';

  @override
  String get engineRestoreBundledDescription => '下载的内核运行异常时，可删除并改用内置内核';

  @override
  String get engineUpdated => '内核已更新，下次启动应用时生效';

  @override
  String engineUpdatePrompt(String size) {
    return '是否下载并更新内核？（$size MB）';
  }

  @override
  String get engineVersion => '内核版本';

  @override
  String engineVersionBundled(String version) {
    return '$version（内置）';
  }

  @override
  String engineVersionDownloaded(String version) {
    return '$version（已下载）';
  }

  @override
  String get errorLogs => '错误日志';

  @override
  String get errorLogsDescription => '闪退、黑屏等异常的记录，仅保存在本机';

  @override
  String get errorLogsEmpty => '没有错误日志';

  @override
  String get errorLogCopied => '错误日志已复制，可粘贴到问题反馈中';

  @override
  String get errorLogKindEngine => '运行出错';

  @override
  String get errorLogKindStart => '启动失败';

  @override
  String get errorLogKindEarlyExit => '启动后很快退出';

  @override
  String get errorLogKindBlankScreen => '画面长时间为单一颜色';

  @override
  String get errorLogKindProcess => '模拟器闪退';

  @override
  String get errorLogKindApp => '界面异常';

  @override
  String get mrpCrashedLogSaved => '应用异常退出，已保存错误日志';

  @override
  String get previousCrashLogSaved => '模拟器上次异常退出，已保存错误日志';

  @override
  String get view => '查看';

  @override
  String get shareErrorLog => '分享日志和 MRP（zip）';

  @override
  String get errorLogMrpMissing => '部分 MRP 文件已不存在，zip 中缺少这些文件';

  @override
  String get errorLogShareFailed => '分享错误日志失败';

  @override
  String get enableNotifications => '开启通知';

  @override
  String get enterFullscreen => '进入全屏';

  @override
  String get expandFilters => '展开筛选';

  @override
  String get exitFullscreen => '退出全屏';

  @override
  String fileDeleted(String name) {
    return '已删除文件：$name';
  }

  @override
  String get fileHeaderName => '包内文件名';

  @override
  String get fileName => '文件名';

  @override
  String fileNotFoundRemoved(String name) {
    return '文件不存在，已从列表移除：$name';
  }

  @override
  String get fullKeypad => '全键';

  @override
  String get game => '游戏';

  @override
  String get goEnable => '去开启';

  @override
  String get imageProcessingMode => '图像处理方式';

  @override
  String imageProcessingModeValue(String mode) {
    return '图像处理方式: $mode';
  }

  @override
  String get importMrpFile => '导入 MRP 文件';

  @override
  String get input => '输入';

  @override
  String get installerOpened => '已打开安装程序';

  @override
  String joinedAt(String date) {
    return '加入时间 $date';
  }

  @override
  String get joinedTime => '加入时间';

  @override
  String get joystick => '摇杆';

  @override
  String get keyLogCopied => '按键日志已复制';

  @override
  String get keyTest => '按键测试';

  @override
  String get keyTestDescription => '记录物理按键和左右软键映射';

  @override
  String get latest => '最新';

  @override
  String latestVersion(String version) {
    return '最新版本 $version';
  }

  @override
  String get left => '左';

  @override
  String get leftSoftKey => '左软键';

  @override
  String get loadMoreFailed => '加载下一页失败';

  @override
  String get local => '本地';

  @override
  String get memorySize => '内存大小';

  @override
  String get memorySizeDescription => '应用可见内存，下次启动应用时生效';

  @override
  String get more => '更多';

  @override
  String get mrpDirectoryNotReady => 'MRP 目录还没有准备好';

  @override
  String get mrpHeader => 'MRP 头';

  @override
  String get newVersionAvailable => '发现新版本';

  @override
  String newVersionAvailableWithVersion(String version) {
    return '发现新版本 $version';
  }

  @override
  String newEngineAvailable(String version) {
    return '发现新内核 $version';
  }

  @override
  String get noKeypad => '无键盘';

  @override
  String get noMrpFiles => '没有 MRP 文件，点击右上角按钮导入';

  @override
  String get noSearchResults => '没有找到相关应用或游戏';

  @override
  String get noVersionsAvailable => '暂无可用版本';

  @override
  String get newest => '新发布';

  @override
  String get notRecognized => '未识别';

  @override
  String get numericKeypad => '9键';

  @override
  String get feedback => '问题反馈';

  @override
  String get feedbackDescription => '前往 GitHub Issues 提交问题或建议';

  @override
  String get openGitHubFailed => '无法打开 GitHub';

  @override
  String get path => '路径';

  @override
  String get mostDownloaded => '下载多';

  @override
  String get pressPhysicalKeyForLog => '按下物理按键后，这里会显示日志';

  @override
  String publishedAt(String date) {
    return '发布于 $date';
  }

  @override
  String get releaseDate => '发布时间';

  @override
  String get resolution => '分辨率';

  @override
  String get retry => '重试';

  @override
  String get right => '右';

  @override
  String get rightSoftKey => '右软键';

  @override
  String get run => '运行';

  @override
  String get search => '搜索';

  @override
  String get searchAppsHint => '搜索软件或游戏';

  @override
  String get searchFailed => '搜索失败';

  @override
  String get searchHistory => '搜索历史';

  @override
  String get searchResults => '搜索结果';

  @override
  String get settings => '设置';

  @override
  String get software => '软件';

  @override
  String get sort => '排序';

  @override
  String get store => '商店';

  @override
  String get switchImageProcessingMode => '图像处理方式';

  @override
  String get switchKeypad => '切换键盘';

  @override
  String get switchResolution => '切换分辨率';

  @override
  String get switchToDarkMode => '切换到深色模式';

  @override
  String get switchToLightMode => '切换到浅色模式';

  @override
  String get themeFollowSystemDisabled => '切换成功，关闭了深色跟随系统';

  @override
  String get unknownManufacturer => '未知厂商';

  @override
  String get up => '上';

  @override
  String get upToDate => '已是最新版本';

  @override
  String get update => '更新';

  @override
  String get updateCheckFailed => '检查更新失败，请稍后重试';

  @override
  String get updateDownloadPrompt => '是否下载并安装更新？';

  @override
  String get updateFailed => '更新失败';

  @override
  String get valid => '有效';

  @override
  String get vendor => '厂商';

  @override
  String get versionAndResolution => '版本与分辨率';

  @override
  String get versionInfoUnavailable => '版本信息不可用';

  @override
  String versionLabel(String version) {
    return '版本 $version';
  }

  @override
  String get versionLoadFailed => '版本加载失败';

  @override
  String get versionNumber => '版本号';

  @override
  String get versionReading => '正在读取版本...';

  @override
  String get waitForKey => '等待按键';

  @override
  String get updateLater => '稍后';

  @override
  String get goToNotificationSettings => '去开启';

  @override
  String get allowInstallThenContinue => '允许后会自动继续安装';

  @override
  String get storeEndReached => '已经到底了';

  @override
  String get down => '下';

  @override
  String get browseLocalFolder => '浏览本地文件夹';

  @override
  String get localFolder => '本地文件夹';

  @override
  String get chooseFolder => '选择文件夹';

  @override
  String get switchFolder => '切换文件夹';

  @override
  String get chooseFolderPrompt => '请选择包含 MRP 文件的本地文件夹';

  @override
  String get folderEmptyNoMrp => '当前文件夹没有 MRP 文件';

  @override
  String get folderLoadFailed => '读取文件夹失败';

  @override
  String get filterMrpHint => '按名称、文件名或厂商筛选';

  @override
  String get imported => '已导入';

  @override
  String get importToLocal => '导入到本地';

  @override
  String get importAndRun => '导入并运行';

  @override
  String importSelected(int count) {
    return '导入所选 ($count)';
  }

  @override
  String selectedCount(int count) {
    return '已选 $count 项';
  }

  @override
  String get selectAll => '全选';

  @override
  String get multiSelect => '多选';

  @override
  String importedMrpCount(int count) {
    return '已导入 $count 个 MRP 文件';
  }

  @override
  String get importFailed => '导入失败';

  @override
  String get fileSize => '文件大小';

  @override
  String get mrpPreview => 'MRP 信息预览';
}
