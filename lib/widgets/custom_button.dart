import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';

/// Tactile 3D cartoon arcade button with spring press compression and audio/haptics.
/// Works safely both at fixed [width] and unconstrained inside [Row]/[Wrap].
class CustomButton extends StatefulWidget {
  const CustomButton({
    super.key,
    required this.onPressed,
    this.label,
    this.icon,
    this.color = AppColors.mintGreen,
    this.shadowColor = AppColors.emeraldDark,
    this.textColor = Colors.white,
    this.height = 58,
    this.width,
    this.borderRadius = 20,
    this.fontSize = 20,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
    this.showShadowBlur = true,
  }) : assert(label != null || icon != null);

  final VoidCallback onPressed;
  final String? label;
  final IconData? icon;
  final Color color;
  final Color shadowColor;
  final Color textColor;
  final double height;
  final double? width;
  final double borderRadius;
  final double fontSize;
  final EdgeInsetsGeometry padding;
  final bool showShadowBlur;

  @override
  State<CustomButton> createState() => _CustomButtonState();
}

class _CustomButtonState extends State<CustomButton> {
  bool _isPressed = false;

  void _setPressed(bool value) {
    if (_isPressed != value) {
      setState(() => _isPressed = value);
    }
  }

  void _handleTap() {
    if (Get.isRegistered<SettingsController>()) {
      Get.find<SettingsController>().playButtonFeedback();
    }
    widget.onPressed();
  }

  @override
  Widget build(BuildContext context) {
    const double lipHeight = 6.0;
    final double pressOffset = _isPressed ? lipHeight - 1.5 : 0.0;

    return GestureDetector(
      onTapDown: (_) => _setPressed(true),
      onTapUp: (_) => _setPressed(false),
      onTapCancel: () => _setPressed(false),
      onTap: _handleTap,
      child: AnimatedScale(
        scale: _isPressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        child: Padding(
          padding: const EdgeInsets.only(bottom: lipHeight),
          child: Stack(
            fit: StackFit.passthrough,
            clipBehavior: Clip.none,
            children: [
              // 3D bottom lip anchored below the non-positioned button face
              Positioned(
                left: 0,
                right: 0,
                top: lipHeight,
                bottom: -lipHeight,
                child: Container(
                  decoration: BoxDecoration(
                    color: widget.shadowColor,
                    borderRadius: BorderRadius.circular(widget.borderRadius),
                    border: Border.all(
                      color: AppColors.inkOutline,
                      width: 2.5,
                    ),
                    boxShadow: widget.showShadowBlur
                        ? const [
                            BoxShadow(
                              color: Color(0x380E1E36),
                              offset: Offset(0, 6),
                              blurRadius: 10,
                            ),
                          ]
                        : null,
                  ),
                ),
              ),
              // Non-positioned main face so Stack always has intrinsic bounds
              AnimatedContainer(
                duration: const Duration(milliseconds: 80),
                curve: Curves.easeOut,
                transform: Matrix4.translationValues(0, pressOffset, 0),
                width: widget.width,
                height: widget.height,
                padding: widget.padding,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color.lerp(widget.color, Colors.white, 0.20)!,
                      widget.color,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(widget.borderRadius),
                  border: Border.all(
                    color: AppColors.inkOutline,
                    width: 2.5,
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      left: 6,
                      right: 6,
                      top: 3,
                      height: 8,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0x45FFFFFF),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    Center(
                      widthFactor: widget.width == null ? 1.0 : null,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (widget.icon != null)
                            Icon(
                              widget.icon,
                              color: widget.textColor,
                              size: widget.fontSize + 5,
                              shadows: const [
                                Shadow(
                                  color: Color(0x44000000),
                                  offset: Offset(0, 2),
                                  blurRadius: 2,
                                ),
                              ],
                            ),
                          if (widget.icon != null && widget.label != null)
                            const SizedBox(width: 8),
                          if (widget.label != null)
                            Flexible(
                              child: Text(
                                widget.label!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.buttonLabel.copyWith(
                                  fontSize: widget.fontSize,
                                  color: widget.textColor,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
