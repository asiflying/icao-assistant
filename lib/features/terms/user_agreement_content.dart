import 'package:flutter/material.dart';

/// 用户协议内容组件
///
/// 纯展示组件，不含任何交互逻辑。
/// 被 [TermsPage]（首次启动）和 [UserAgreementPage]（设置页入口）共用。
///
/// 格式说明：
/// - 居中标题：Center + Text(headlineSmall + bold)
/// - 加粗标签行：Text.rich，标签词加粗
/// - 整段加粗：Text(bold)
/// - 章节标题(##)：Text(titleMedium + bold)，上方间距 16
/// - 小节标题(###)：Text(bodyLarge + bold)，上方间距 12
/// - 段落内部分加粗：Text.rich + 多个 TextSpan
/// - 普通段落/有序列表：Text(bodyMedium)
class UserAgreementContent extends StatelessWidget {
  const UserAgreementContent({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ===== 居中标题 =====
        Center(
          child: Text(
            '阿思ICAO助手用户协议及免责声明',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(height: 16),

        // ===== 加粗标签行：更新日期 / 生效日期 =====
        _boldLabelLine(theme, '更新日期', '2026年7月3日'),
        const SizedBox(height: 4),
        _boldLabelLine(theme, '生效日期', '2026年7月3日'),
        const SizedBox(height: 12),

        // ===== 欢迎段落（普通段落） =====
        _paragraph(
          theme,
          '欢迎您使用"阿思ICAO助手"（以下简称"本软件"）。本软件是一款基于 Flutter 框架开发的安卓原生独立应用程序（包名：com.asi.icao.assistant）。在您下载、安装、使用本软件之前，请务必仔细阅读、充分理解本《用户协议及免责声明》（以下简称"本协议"）的全部条款，特别是免除或限制责任的条款、法律适用和争议解决条款。',
        ),
        const SizedBox(height: 8),

        // ===== 整段加粗段落 =====
        Text(
          '您的下载、安装、打开或使用等行为，即视为您已阅读并自愿接受本协议的全部内容，同意受本协议各项条款的约束。如果您不同意本协议的任何内容，请立即停止安装或使用本软件，并从您的设备中卸载。',
          textAlign: TextAlign.left,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),

        // ===== 第一章 =====
        _chapterTitle(theme, '第一章 总则与软件性质声明'),

        _sectionTitle(theme, '1.1 软件定位'),
        _paragraph(
          theme,
          '"阿思ICAO助手"是一款致力于为航空英语学习者提供辅助性听力训练的工具。本软件核心功能基于底层的 ExoPlayer 引擎，为用户提供 `.opus` 等格式音频的本地化播放、倍速调节及中英双语文本对照服务。',
        ),
        const SizedBox(height: 8),

        _sectionTitle(theme, '1.2 纯公益与非盈利性质'),
        _partialBoldParagraph(
          theme,
          beforeBold:
              '本软件的开发与发布完全基于开发者的技术实践、个人兴趣以及对航空英语学习者的公益分享精神。',
          boldText:
              '本软件为纯公益性质的免费工具，未植入任何付费解锁、VIP订阅、广告弹窗等商业收费模块，绝无任何形式的直接或间接盈利商业用途。',
        ),
        const SizedBox(height: 8),

        // ===== 第二章 =====
        _chapterTitle(theme, '第二章 知识产权及资源来源特别声明'),

        _sectionTitle(theme, '2.1 数据资源的来源'),
        _partialBoldParagraph(
          theme,
          beforeBold:
              '本软件内部展示及使用的所有内容，包括但不限于相关的中英文句子文本、中文释义、对应的音频录音文件以及"一言"模块接入的数据，',
          boldText:
              '均完全来源于互联网公开渠道的广泛收集、热心网友分享以及开源素材的整理。',
        ),
        const SizedBox(height: 8),

        _sectionTitle(theme, '2.2 版权归属与侵权处理'),
        _paragraph(
          theme,
          '本软件不对上述收集自网络的文本、音频等素材主张任何所有权或著作权。各项原始数据及音视频资源的知识产权均归属于其原作者或原版权方所有。本软件仅作为一种技术载体，将这些零散的网络资源进行结构化呈现（如按等级排序、自动播放等），以方便学习者交流与参考。',
        ),
        const SizedBox(height: 8),
        _paragraph(
          theme,
          '如果您是相关资源的版权所有者，且认为本软件的免费展示行为侵犯了您的合法权益，请通过开发者提供的联系方式与我们联系，并提供相应的权属证明。我们在核实后，将在第一时间进行删除、下架或脱敏处理。',
        ),
        const SizedBox(height: 8),

        _sectionTitle(theme, '2.3 禁止商业化挪用'),
        _partialBoldParagraph(
          theme,
          beforeBold: '鉴于本软件物料的来源于网络收集且以公益目的发布，',
          boldText:
              '用户不得将本软件内的任何文本、音频资源提取后用于任何商业出版、二次贩卖、付费培训等盈利性活动。',
        ),
        const SizedBox(height: 8),

        // ===== 第三章 =====
        _chapterTitle(theme, '第三章 免责声明'),

        _sectionTitle(theme, '3.1 内容准确性与有效性免责'),
        _partialBoldParagraph(
          theme,
          beforeBold:
              '航空通讯（ICAO标准）是一项对精准度、规范性要求极其严苛的专业领域。本软件所整理的英文原文与中文释义仅供基础语言学习和日常参考。',
          boldText:
              '本软件不对所提供内容的绝对准确性、时效性、完整性或是否完全符合国际民航组织（ICAO）的最新标准提供任何明示或暗示的保证。',
        ),
        const SizedBox(height: 8),

        _sectionTitle(theme, '3.2 替代性与考核免责'),
        _partialBoldThreeParts(
          theme,
          beforeBold: '本软件仅为辅助型学习工具，',
          boldText: '绝不能替代任何正规的航空英语培训课程，亦不能作为通过专业考核的官方依据',
          afterBold:
              '（例如，不能作为替代中国民航大学飞行分校等专业航空院校官方教学标准、或民航局 PEPEC 考试要求的依据）。用户在真实的飞行驾驶、空地通讯、模拟机训练以及航空器运行过程中，必须严格遵守官方颁布的手册、标准通话用语（SOP）及相关适航规定。因用户过度依赖本软件内容而在实际操作或考试中产生的任何失误、损失或纠纷，本软件及开发者概不负责。',
        ),
        const SizedBox(height: 8),

        _sectionTitle(theme, '3.3 软件运行与设备免责'),
        _paragraph(
          theme,
          '本软件按"现状"（As is）提供。虽然开发者已力求提升软件的用户体验，但无法保证软件在所有安卓设备或操作系统版本上都能无缺陷、无卡顿地运行。对于因不可抗力、设备系统兼容性问题、第三方组件故障或用户误操作导致的音频无法播放、软件闪退、设备数据损坏等直接或间接损失，开发者不承担任何赔偿责任。',
        ),
        const SizedBox(height: 8),

        // ===== 第四章 =====
        _chapterTitle(theme, '第四章 用户权利与行为规范'),

        _sectionTitle(theme, '4.1 用户的基本权利'),
        _paragraph(
          theme,
          '用户有权在非商业用途的前提下，自由下载、安装并在遵守本协议的基础上使用本软件的各项功能（包括播放控制、排序切换、主题设置等）。',
        ),
        const SizedBox(height: 8),

        _sectionTitle(theme, '4.2 行为红线'),
        _paragraph(theme, '在合法使用本软件的过程中，用户不得从事以下行为：'),
        const SizedBox(height: 4),
        _listItem(
          theme,
          '1. 对本软件进行反向工程（Reverse Engineer）、反向编译（Decompile）或反汇编（Disassemble）。',
        ),
        const SizedBox(height: 4),
        _listItem(
          theme,
          '2. 修改、破坏本软件的包名（`com.asi.icao.assistant`）或绕过本软件的业务逻辑进行恶意调用。',
        ),
        const SizedBox(height: 4),
        _listItem(
          theme,
          '3. 将本软件重新打包后在第三方应用市场以上架收费、捆绑广告等形式进行二次分发。',
        ),
        const SizedBox(height: 4),
        _listItem(
          theme,
          '4. 利用本软件从事任何违反当地法律法规、违背公序良俗的活动。',
        ),
        const SizedBox(height: 8),

        // ===== 第五章 =====
        _chapterTitle(theme, '第五章 隐私保护与数据安全'),

        _sectionTitle(theme, '5.1 本地化运行声明'),
        _paragraph(
          theme,
          '"阿思ICAO助手"是一款高度注重隐私的本地化应用。根据本软件的开发设计规范，本软件主要读取预置或本地存储的音频和文本对照表。',
        ),
        const SizedBox(height: 8),

        _sectionTitle(theme, '5.2 数据不收集'),
        _partialBoldThreeParts(
          theme,
          beforeBold: '我们在此郑重声明：',
          boldText:
              '本软件不会在后台偷偷收集您的个人身份信息、地理位置、通讯录、相册等敏感数据；',
          afterBold:
              '用户的设置偏好（如主题模式、播放速度、循环模式等）仅保存在用户设备的本地存储中，不会被上传至任何第三方服务器进行分析或商业变现。',
        ),
        const SizedBox(height: 8),

        // ===== 第六章 =====
        _chapterTitle(theme, '第六章 协议的变更与终止'),

        _sectionTitle(theme, '6.1 协议修改权'),
        _paragraph(
          theme,
          '随着技术演进或项目开发计划的推进（如后续"一言"模块的具体功能落地），开发者保留在必要时修改本协议的权利。修改后的协议一旦在软件内或发布渠道公布即自动生效，不再另行单独通知。如果您继续使用本软件，即表示接受修改后的协议。',
        ),
        const SizedBox(height: 8),

        _sectionTitle(theme, '6.2 服务终止'),
        _paragraph(
          theme,
          '本软件为免费公益项目，开发者有权根据自身的时间精力、技术栈更新（如 Flutter 版本更迭）或其他原因，随时决定暂停、终止本软件的更新或永久停止服务，而无需向用户承担任何违约或赔偿责任。',
        ),
        const SizedBox(height: 8),

        // ===== 第七章 =====
        _chapterTitle(theme, '第七章 附则'),
        _listItem(
          theme,
          '1. 本协议的订立、执行和解释及争议的解决均应适用中华人民共和国法律。',
        ),
        const SizedBox(height: 4),
        _listItem(
          theme,
          '2. 如本协议中的任何条款无论因何种原因完全或部分无效或不具有执行力，本协议的其余条款仍应有效并且有约束力。',
        ),
        const SizedBox(height: 4),
        _listItem(
          theme,
          '3. 本协议的最终解释权归"阿思ICAO助手"个人开发者"阿思也会飞"所有。',
        ),
      ],
    );
  }

  /// 构建加粗标签行（如"更新日期：2026年7月3日"）
  ///
  /// [label] 部分加粗显示，[value] 部分正常显示。
  Widget _boldLabelLine(ThemeData theme, String label, String value) {
    return Text.rich(
      TextSpan(
        style: theme.textTheme.bodyMedium,
        children: [
          TextSpan(
            text: label,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          TextSpan(text: '：$value'),
        ],
      ),
      textAlign: TextAlign.left,
    );
  }

  /// 构建章节标题（## 级别）
  ///
  /// 使用 titleMedium 字号 + 粗体，上方有 16 的间距。
  Widget _chapterTitle(ThemeData theme, String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Text(
        text,
        textAlign: TextAlign.left,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  /// 构建小节标题（### 级别）
  ///
  /// 使用 bodyLarge 字号 + 粗体，上方有 12 的间距。
  Widget _sectionTitle(ThemeData theme, String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        text,
        textAlign: TextAlign.left,
        style: theme.textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  /// 构建普通段落
  Widget _paragraph(ThemeData theme, String text) {
    return Text(
      text,
      textAlign: TextAlign.left,
      style: theme.textTheme.bodyMedium,
    );
  }

  /// 构建有序列表项
  Widget _listItem(ThemeData theme, String text) {
    return Text(
      text,
      textAlign: TextAlign.left,
      style: theme.textTheme.bodyMedium,
    );
  }

  /// 构建段落内部分加粗（前半段正常 + 后半段加粗）
  ///
  /// 用于类似 `正常文字**加粗文字**` 的格式。
  Widget _partialBoldParagraph(
    ThemeData theme, {
    required String beforeBold,
    required String boldText,
  }) {
    return Text.rich(
      TextSpan(
        style: theme.textTheme.bodyMedium,
        children: [
          TextSpan(text: beforeBold),
          TextSpan(
            text: boldText,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ],
      ),
      textAlign: TextAlign.left,
    );
  }

  /// 构建段落内部分加粗（三段式：前正常 + 中加粗 + 后正常）
  ///
  /// 用于类似 `正常文字**加粗文字**正常文字` 的格式。
  Widget _partialBoldThreeParts(
    ThemeData theme, {
    required String beforeBold,
    required String boldText,
    required String afterBold,
  }) {
    return Text.rich(
      TextSpan(
        style: theme.textTheme.bodyMedium,
        children: [
          TextSpan(text: beforeBold),
          TextSpan(
            text: boldText,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          TextSpan(text: afterBold),
        ],
      ),
      textAlign: TextAlign.left,
    );
  }
}
