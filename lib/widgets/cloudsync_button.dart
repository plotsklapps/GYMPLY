import 'package:gymply/services/cloudsync_service.dart';
import 'package:material_ui/material_ui.dart';

/// Official-style provider connect button:
/// - Android: Google 4-color "G" mark + "Continue with Google" (per Google
///   Sign-In branding guidelines).
/// - iOS / iPadOS: Apple monochrome button with iCloud symbol +
///   "Enable iCloud Sync".
class CloudSyncConnectButton extends StatelessWidget {
  const CloudSyncConnectButton({
    required this.onPressed,
    this.isLoading = false,
    this.labelOverride,
    super.key,
  });

  final VoidCallback? onPressed;
  final bool isLoading;
  final String? labelOverride;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final bool isIOS = cloudSyncService.isIOSICloud;

    if (isIOS) {
      final Color bgColor = isDark ? Colors.white : Colors.black;
      final Color fgColor = isDark ? Colors.black : Colors.white;
      return SizedBox(
        width: double.infinity,
        height: 48,
        child: ElevatedButton(
          onPressed: isLoading ? null : onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: bgColor,
            foregroundColor: fgColor,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: isLoading
              ? SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: fgColor,
                  ),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.cloud, size: 20, color: fgColor),
                    const SizedBox(width: 10),
                    Text(
                      labelOverride ?? 'Enable iCloud Sync',
                      style: TextStyle(
                        color: fgColor,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
        ),
      );
    }

    // Android: Official Google Sign-In neutral light/dark styling.
    final Color bgColor = isDark ? const Color(0xFF131314) : Colors.white;
    final Color fgColor = isDark
        ? const Color(0xFFE3E3E3)
        : const Color(0xFF1F1F1F);
    final Color borderColor = isDark
        ? const Color(0xFF8E918F)
        : const Color(0xFF747775);

    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton(
        onPressed: isLoading ? null : onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: bgColor,
          foregroundColor: fgColor,
          side: BorderSide(color: borderColor),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
        child: isLoading
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: fgColor,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CustomPaint(painter: _GoogleGLogoPainter()),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    labelOverride ?? 'Continue with Google',
                    style: TextStyle(
                      color: fgColor,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Crisp vector rendering of the official 4-color Google "G" mark.
class _GoogleGLogoPainter extends CustomPainter {
  const _GoogleGLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final double strokeWidth = w * 0.2;
    final Rect rect = Rect.fromLTWH(
      strokeWidth / 2,
      strokeWidth / 2,
      w - strokeWidth,
      h - strokeWidth,
    );

    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt
      ..color = const Color(0xFFEA4335);

    // Red (top-left to top-right)
    canvas.drawArc(rect, -2.55, 1.85, false, paint);

    // Yellow (left)
    paint.color = const Color(0xFFFBBC05);
    canvas.drawArc(rect, 2.55, 1.18, false, paint);

    // Green (bottom)
    paint.color = const Color(0xFF34A853);
    canvas.drawArc(rect, 0.72, 1.83, false, paint);

    // Blue (right + horizontal crossbar)
    paint.color = const Color(0xFF4285F4);
    canvas.drawArc(rect, -0.02, 0.76, false, paint);

    final Paint barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.fill;
    canvas.drawRect(
      Rect.fromLTWH(
        w * 0.5,
        h * 0.5 - strokeWidth * 0.48,
        w * 0.46,
        strokeWidth * 0.96,
      ),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
