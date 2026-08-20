# 单词听写（Word Dictation）

本地 PDF 词表导入 + **顺序分批抽词** + **两阶段混合练习** + 错题循环重测 + **已学词库复习** + **发音设置** 的安卓单词听写 App。
适合使用「不背单词」等 App 背词、但希望额外做**听写**巩固拼写的场景。

## 核心功能

| 功能 | 说明 |
| --- | --- |
| 📄 PDF 导入 | `file_picker` 选择手机内 PDF（文字版），`syncfusion_flutter_pdf` **逐页**抽取文本，正则提取「英文单词 + 中文释义」；支持同行式 / 两行式 / 表格单元格逐行 / 释义换行续接 / 序号、音标、词性等排版，自动过滤 `List`、`No.`、`Word`、`Meaning`、`D1` 等页眉水印与词性缩写 |
| 🔢 顺序分批抽词 | 词表严格保持 PDF 原序，`learningIndex` 指针按批推进：第 1 批取 `[0, N)`，第 2 批取 `[N, 2N)`…；剩余不足 N 个时取剩余全部，通关后提示整本完成并重置进度 |
| 🎯 两阶段混合练习 | 每批 N 词生成 **2N 道题**：第一阶段拼写听写（批内第一次乱序）；第二阶段听音选义（**第二次独立乱序**，朗读单词后从 4 个中文释义中四选一，干扰项优先取本轮释义、不足时从全局词库补齐，选项 A/B/C/D 乱序排布） |
| 🔁 错题循环（按单词去重） | 任一阶段答错均记为单词未掌握，错题队列按 **Word 去重**；2N 题结束后自动提示，仅对错词重新生成「拼写+选义」双倍混合题，直到全部过关 |
| 💾 数据约束 | 2N 题底层只对应 N 个 Word 实体；结算与已学词库**按 Word 存取**，绝不按题入库（不会出现重复或 20 个条目） |
| 🎓 已学词库 | 通关批次按 Word 自动标记"已学"；首页可进入「已学词库」按学习时间或词表原序查看，支持自定义复习数量（10/20/50）或「全部复习」，复习同样采用两阶段混合题并遵循错题循环 |
| 🔊 发音设置 | 首页右上角设置入口：美音 en-US / 英音 en-GB；发音源可选「真人网络发音（有道在线音频，音质高）」（断网自动回退离线 TTS）或「系统离线 TTS」；语速 0.5x~1.2x（默认 0.9x），全部持久化 |
| ⌨️ 键盘拼写 | 拼写阶段使用系统原生输入法逐字输入（无拼图式选词）；发音自动朗读，可随时点击重听 |

## 技术栈

- Flutter 3.47（Dart 3.13）
- `flutter_tts` (^4.2.3) — 系统离线 TTS（回退方案）
- `audioplayers` (^6.8.1) — 有道真人网络发音播放
- `file_picker` (^12.0.0) — 选择本地 PDF（`PlatformFile.readAsBytes()` 直接读字节，Android 上无需存储权限）
- `syncfusion_flutter_pdf` (^28.2.9) — PDF 逐页文本抽取
- `shared_preferences` (^2.3.4) — 持久化词表 / 学习指针 / 已学词库 / 错题本 / 视觉与发音偏好
- `path_provider` (^2.1.5) — 自定义壁纸持久化到应用文档目录
- 视觉体系：全局玻璃背景（`BackdropFilter` 模糊 + 遮罩色调 + 镜面高光），
  液态玻璃模式附带 `shaders/lens.frag` 折射/色差片元着色器（Impeller，失败自动降级）
- 状态管理：原生 `ChangeNotifier` + `ListenableBuilder`（零额外依赖）

## 目录结构

```
lib/
├── main.dart                      # 入口（全局设置加载 + 主题随遮罩色调切换）
├── app_settings.dart              # AppSettings 控制器 + SettingsScope（全局设置上下文）
├── models/
│   ├── word.dart                  # 词条模型
│   ├── question.dart              # 题目模型（拼写/选义、选项、作答）
│   ├── pronunciation_settings.dart# 发音偏好（口音/发音源/语速）
│   ├── visual_settings.dart       # 视觉设置（壁纸/玻璃风格/模糊度/透明度/色调）
│   └── mistake_entry.dart         # 错题本条目（单词 + 答错次数 + 最近时间）
├── services/
│   ├── pdf_word_parser.dart       # PDF 逐页解析 + 正则提取
│   ├── audio_player_service.dart  # 统一音频播放（网络真人发音→离线TTS回退）
│   └── word_store.dart            # 词表/进度/已学词库/错题本/视觉/发音持久化
├── managers/dictation_manager.dart# 听写状态机（顺序分批/批内乱序/错题循环/复习/错题本）
├── screens/
│   ├── app_shell.dart             # 外壳：底部三 Tab（背词/词库/错题）+ 右上角设置
│   ├── study_screen.dart          # 背词：进度大字卡 + 抽词量滑块 + 开始听写
│   ├── library_screen.dart        # 词库：词表信息/预览 + 已学词库与复习入口
│   ├── mistakes_screen.dart       # 错题本：错词档案 + 专项循环重听
│   ├── settings_screen.dart       # 设置：PDF 导入/重置进度/壁纸/玻璃风格参数/发音
│   ├── dictation_screen.dart      # 听音 + 键盘拼写 + 重听
│   ├── result_screen.dart         # 结算 + 错题重听 + 下一批 + 整本完成提示
│   └── review_screen.dart         # 已学词库查看 + 复习设置
└── widgets/
    ├── app_background.dart        # 全局背景（壁纸/渐变 + LensShaderManager）
    ├── glass.dart                 # GlassSurface 玻璃表面（模糊/折射/高光）
    └── glass_bottom_bar.dart      # 毛玻璃底部导航栏
shaders/lens.frag                  # 液态玻璃折射/色差着色器
```

## 构建（Windows）

```bash
flutter pub get
flutter analyze
flutter test                  # 解析器 / 状态机 / 持久化单元测试
flutter build apk --release   # 产物：build/app/outputs/flutter-apk/app-release.apk
```

已在本机验证：`flutter analyze` 零问题、56 个单元测试全部通过、
`flutter build apk --release` 成功产出 **app-release.apk（约 53MB）**。

> 国内网络：`android/settings.gradle.kts` 与 `android/build.gradle.kts`
> 已配置阿里云 Maven 镜像优先、官方仓库回退，拉取依赖更快更稳；
> `android/gradle.properties` 增加了依赖下载超时与重试配置。

将 APK 传到 iQOO 12 安装即可（iQOO 12 为 Android 14/15，满足最低版本要求）。
首次运行前请确认系统已安装 Google 文本转语音引擎（系统设置 → 无障碍 → 文本转语音）。

## 注意事项

1. **PDF 需为文字版**：扫描图片 PDF 无法抽取文本，导入时会给出提示。
2. **解析结果可预览**：导入后首页会显示词表数量与前 20 个词条，请先确认解析正确再开始。
3. **发音设置**：默认「美音 + 真人网络发音 + 0.9x」。真人网络发音需要联网，
   断网/超时自动回退系统离线 TTS（离线 TTS 需设备已安装语音引擎）。
4. **学习进度**：每批听写通关后自动推进并持久化；整本完成后提示并重置进度，
   已学单词保留在「已学词库」中可随时复习（已学/错题均按 Word 存取）。
5. **Syncfusion 许可证**：`syncfusion_flutter_pdf` 社区许可证免费（个人/小团队可免费商用）。
   如需在 Release 中注册，可在 `main()` 中调用
   `SyncfusionLicenseKey.register('你的社区许可证密钥')`。
6. 未配置自定义签名时，Release 构建使用模板自带的 debug 签名，可正常安装。
