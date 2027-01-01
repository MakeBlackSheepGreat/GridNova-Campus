part of '../timetable_page.dart';

/// 课表背景图。
///
/// 图片本身不透明，这里靠 ImageFiltered 做模糊、外面套一层
/// 半透明蒙版控制强度——直接调 opacity 会让下层网格线也变淡。
class _TimetableBackground extends StatelessWidget {
  const _TimetableBackground({
    required this.path,
    required this.opacity,
    required this.blur,
  });

  final String path;
  final double opacity;
  final double blur;

  @override
  Widget build(BuildContext context) {
    Widget img = Image.file(
      File(path),
      fit: BoxFit.cover,
      errorBuilder: (context, error, stack) => const SizedBox.shrink(),
    );

    if (blur > 0) {
      img = ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: img,
      );
    }

    return IgnorePointer(
      child: Opacity(opacity: opacity.clamp(0.0, 1.0), child: img),
    );
  }
}

/// 快捷菜单里的一行操作。
class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.enabled = true,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final color = enabled ? AppTheme.textPrimary : AppTheme.textTertiary;
    return InkWell(
      onTap: enabled ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 19, color: color),
            const SizedBox(width: kIconTextGap),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.body.copyWith(fontSize: 14, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 课表上的自建日程块。
///
/// 视觉上要和课程区分开：
///   * 虚线边框（课程是实线）
///   * 斜纹底（课程是纯色）
///   * 左上角一个「日程」小标
class _EventBlock extends StatelessWidget {
  const _EventBlock({
    required this.event,
    required this.onTap,
    this.isOverlapping = false,
  });

  final CalendarEvent event;
  final VoidCallback onTap;

  /// 是否与课程时间重叠。重叠时边框加粗，提醒用户注意冲突。
  final bool isOverlapping;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppTheme.accent;
    final hh = event.startAt.hour.toString().padLeft(2, '0');
    final mm = event.startAt.minute.toString().padLeft(2, '0');
    final loc = event.location?.trim();

    // 底色用不透明混合而不是半透明。
    //
    // 之前是 accent.withValues(alpha: 0.10)，日程块压在课程块上时
    // 底下的课程名会透上来，两行字叠在一起——这就是「和课表并列时
    // 的显示 bug」。改成不透明底色盖住，信息才读得清。
    final bg = isDark
        ? Color.alphaBlend(
            accent.withValues(alpha: 0.28),
            const Color(0xFF1C2028),
          )
        : Color.alphaBlend(accent.withValues(alpha: 0.14), Colors.white);
    final fg = isDark
        ? Colors.white.withValues(alpha: 0.96)
        : const Color(0xFF1B2028);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(kCardRadius),
        child: Ink(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(kCardRadius),
            border: Border.all(
              color: accent.withValues(alpha: isOverlapping ? 0.85 : 0.6),
              width: isOverlapping ? 1.6 : 1.1,
              // 描边压在圆角内侧：默认居中描边会在 G20 弧线上占半像素，
              // 高 DPI 下就是用户说的「圆角有锯齿」。
              strokeAlign: BorderSide.strokeAlignInside,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.40 : 0.10),
                blurRadius: 4,
                offset: const Offset(0, 1.5),
              ),
            ],
          ),
          // 上下等距：之前 4.5/4 的左右上下不对称，文字看着偏。
          padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 4),
          child: LayoutBuilder(
            builder: (context, box) {
              // 半宽格子放不下「日程」标签 + 时间 + 标题 + 地点四行。
              //
              // 实测 720px 屏、6 列布局时，半宽只有约 46px——
              // 「日程」两个字就要 24px，挤掉之后标题被压成竖排，
              // 还会报 RIGHT OVERFLOWED。
              //
              // 所以窄格子隐藏标签，只留时间。信息密度优先于辨识度：
              // 用户能从边框颜色和位置认出这是日程。
              final narrow = box.maxWidth < 64;

              // 撞课上下分栏后，日程块只剩半格高（约 80px）。
              //
              // 三行（时间 / 标题 / 地点）硬塞会把标题挤到只剩「布…」，
              // 用户看不出这格是什么事。所以矮的时候只留标题：
              // 时间在课表格子里能从位置推断，地点点开就能看到，
              // 唯独标题没有替代品。
              //
              // 96px 大约是「一节课 + 半格余量」——低于这个高度
              // 三行必然打架。
              final short = box.maxHeight < 96;

              // 矮格子（撞课分栏后只剩半格）直接给标题，不走 Column。
              //
              // 走 Column 时实测宽度约束会丢，4 个字的「布局测试」
              // 被压成「布…」——Column 的 crossAxisAlignment.start
              // 让子项按固有尺寸排，Text 拿不到父级的可用宽度。
              // 这里单独返回 Text，宽度由 Positioned 直接约束。
              if (short) {
                if (loc != null && loc.isNotEmpty && box.maxHeight >= 32) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          event.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9.5,
                            height: 1.2,
                            fontWeight: FontWeight.w600,
                            color: fg,
                          ),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '@$loc',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 8,
                          height: 1.1,
                          color: fg.withValues(alpha: 0.72),
                        ),
                      ),
                    ],
                  );
                }
                return Text(
                  event.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9.5,
                    height: 1.25,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 时间行：矮格子藏起来，优先保标题。
                  if (!short)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!narrow) ...[
                          Container(
                            // 装饰小件（徽标底板）用 kDecorRadius(10)；
                            // 格子里只有几十像素宽，左右各 12 会吃掉标签本身。
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 2,
                            ),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.28),
                              borderRadius: BorderRadius.circular(kDecorRadius),
                            ),
                            child: Text(
                              '日程',
                              style: TextStyle(
                                fontSize: 7.5,
                                height: 1.1,
                                fontWeight: FontWeight.w700,
                                color: accent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 3),
                        ],
                        Expanded(
                          child: Text(
                            '$hh:$mm',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 8.5,
                              height: 1.1,
                              fontWeight: FontWeight.w500,
                              color: accent.withValues(alpha: 0.9),
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (!short) const SizedBox(height: 2.5),
                  const SizedBox(height: 2.5),
                  Flexible(
                    child: Text(
                      event.title,
                      maxLines: short ? 1 : (narrow ? 3 : 2),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: narrow ? 9 : 10,
                        height: 1.18,
                        fontWeight: FontWeight.w600,
                        color: fg,
                      ),
                    ),
                  ),
                  if (!short && loc != null && loc.isNotEmpty) ...[
                    const SizedBox(height: 1.5),
                    Text(
                      '@$loc',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 8.5,
                        height: 1.1,
                        color: fg.withValues(alpha: 0.62),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
