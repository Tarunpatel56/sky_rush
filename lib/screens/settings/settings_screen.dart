import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:sky_rush/app/routes.dart';
import 'package:sky_rush/controllers/settings_controller.dart';
import 'package:sky_rush/core/constants/app_constants.dart';
import 'package:sky_rush/core/theme/app_colors.dart';
import 'package:sky_rush/core/theme/app_text_styles.dart';
import 'package:sky_rush/widgets/custom_button.dart';
import 'package:sky_rush/widgets/sky_backdrop.dart';

/// Settings screen for Sound, Music, Vibration, Privacy Policy, and About Info.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = Get.find<SettingsController>();

    return Scaffold(
      body: SkyBackdrop(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Column(
              children: [
                // Header
                Row(
                  children: [
                    CustomButton(
                      width: 50,
                      height: 46,
                      borderRadius: 15,
                      padding: EdgeInsets.zero,
                      icon: Icons.arrow_back_rounded,
                      color: AppColors.cardCream,
                      shadowColor: const Color(0xFFCBB68E),
                      textColor: AppColors.textDark,
                      onPressed: () => Get.back(),
                    ),
                    const Expanded(
                      child: Center(
                        child: Text(
                          'SETTINGS',
                          style: AppTextStyles.headingWhite,
                        ),
                      ),
                    ),
                    const SizedBox(width: 50),
                  ],
                ),

                const SizedBox(height: 18),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 58),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Column(
                        children: [
                          // Pilot Profile & Global Leaderboard entry
                          _CartoonCard(
                            child: Obx(
                              () => Column(
                                children: [
                                  _ActionRow(
                                    key: const Key('edit_player_name_button'),
                                    icon: Icons.badge_rounded,
                                    iconColor: AppColors.skyBlue,
                                    title: 'Player Name',
                                    subtitle:
                                        '${settings.localPlayerName.value.isNotEmpty ? settings.localPlayerName.value : 'Pilot'} • Tap to edit',
                                    onTap: () {
                                      settings.playButtonFeedback();
                                      _showEditPlayerNameDialog(
                                        context,
                                        settings,
                                      );
                                    },
                                  ),
                                  const Divider(
                                    color: AppColors.cardWarmBorder,
                                    height: 22,
                                  ),
                                  _ActionRow(
                                    key: const Key(
                                      'settings_leaderboard_button',
                                    ),
                                    icon: Icons.leaderboard_rounded,
                                    iconColor: AppColors.goldenOrange,
                                    title: 'Global Leaderboard',
                                    subtitle:
                                        'View rankings & Google Play Games sign-in',
                                    onTap: () {
                                      settings.playButtonFeedback();
                                      Get.toNamed<void>(AppRoutes.leaderboard);
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const SizedBox(height: 16),

                          // Audio & Haptics card
                          _CartoonCard(
                            child: Obx(
                              () => Column(
                                children: [
                                  _ToggleRow(
                                    switchKey: const Key('toggle_sound_effects'),
                                    icon: Icons.volume_up_rounded,
                                    iconColor: AppColors.mintGreen,
                                    title: 'Sound Effects',
                                    subtitle: 'Flap, score chimes & impacts',
                                    value: settings.soundEnabled.value,
                                    onChanged: (v) => settings.toggleSound(v),
                                  ),
                                  const Divider(
                                    color: AppColors.cardWarmBorder,
                                    height: 24,
                                  ),
                                  _ToggleRow(
                                    switchKey: const Key('toggle_music'),
                                    icon: Icons.music_note_rounded,
                                    iconColor: AppColors.skyBlue,
                                    title: 'Background Music',
                                    subtitle: 'Upbeat sky arcade soundtrack',
                                    value: settings.musicEnabled.value,
                                    onChanged: (v) => settings.toggleMusic(v),
                                  ),
                                  const Divider(
                                    color: AppColors.cardWarmBorder,
                                    height: 24,
                                  ),
                                  _ToggleRow(
                                    switchKey: const Key('toggle_vibration'),
                                    icon: Icons.vibration_rounded,
                                    iconColor: AppColors.goldenOrange,
                                    title: 'Vibration',
                                    subtitle: 'Tactile feedback on flaps & hits',
                                    value: settings.vibrationEnabled.value,
                                    onChanged: (v) => settings.toggleVibration(v),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const SizedBox(height: 16),

                          // Dynamic Day/Night & Weather environment controls
                          _CartoonCard(
                            child: Obx(
                              () => Column(
                                children: [
                                  _ToggleRow(
                                    switchKey: const Key(
                                      'toggle_dynamic_day_night',
                                    ),
                                    icon: Icons.wb_sunny_rounded,
                                    iconColor: AppColors.goldenOrange,
                                    title: 'Dynamic Day/Night',
                                    subtitle:
                                        'Cycle morning, day, sunset & night sky',
                                    value:
                                        settings.dynamicDayNightEnabled.value,
                                    onChanged: (v) =>
                                        settings.toggleDynamicDayNight(v),
                                  ),
                                  const Divider(
                                    color: AppColors.cardWarmBorder,
                                    height: 24,
                                  ),
                                  _ToggleRow(
                                    switchKey: const Key(
                                      'toggle_weather_effects',
                                    ),
                                    icon: Icons.cloud_rounded,
                                    iconColor: AppColors.royalBlue,
                                    title: 'Weather Effects',
                                    subtitle:
                                        'Soft clouds, rain, lightning & light snow',
                                    value:
                                        settings.weatherEffectsEnabled.value,
                                    onChanged: (v) =>
                                        settings.toggleWeatherEffects(v),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const SizedBox(height: 16),

                          // Career Stats summary
                          _CartoonCard(
                            child: Obx(
                              () => Row(
                                children: [
                                  Expanded(
                                    child: _MiniStat(
                                      label: 'BEST SCORE',
                                      value: '${settings.bestScore.value}',
                                      icon: Icons.emoji_events_rounded,
                                      color: AppColors.goldenOrange,
                                    ),
                                  ),
                                  Container(
                                    width: 2,
                                    height: 44,
                                    color: AppColors.cardWarmBorder,
                                  ),
                                  Expanded(
                                    child: _MiniStat(
                                      label: 'TOTAL FLIGHTS',
                                      value: '${settings.totalGamesPlayed.value}',
                                      icon: Icons.flight_rounded,
                                      color: AppColors.skyBlue,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const SizedBox(height: 16),

                          // Info & Legal options
                          _CartoonCard(
                            child: Column(
                              children: [
                                _ActionRow(
                                  icon: Icons.privacy_tip_rounded,
                                  iconColor: AppColors.purpleAccent,
                                  title: 'Privacy Policy',
                                  subtitle: 'Offline data & zero tracking info',
                                  onTap: () {
                                    settings.playButtonFeedback();
                                    _showPrivacyPolicyDialog(context);
                                  },
                                ),
                                const Divider(
                                  color: AppColors.cardWarmBorder,
                                  height: 22,
                                ),
                                _ActionRow(
                                  icon: Icons.info_rounded,
                                  iconColor: AppColors.royalBlue,
                                  title: 'About Sky Rush',
                                  subtitle:
                                      'Version ${AppConstants.appVersion} • Built with Flutter & Flame',
                                  onTap: () {
                                    settings.playButtonFeedback();
                                    _showAboutDialog(context, settings);
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showEditPlayerNameDialog(
    BuildContext context,
    SettingsController settings,
  ) {
    showDialog<void>(
      context: context,
      builder: (ctx) => _EditPlayerNameDialog(settings: settings),
    );
  }

  void _showPrivacyPolicyDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardCream,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: AppColors.inkOutline, width: 3),
        ),
        title: const Text('Privacy Policy', style: AppTextStyles.heading),
        content: const SingleChildScrollView(
          child: Text(
            'Sky Rush respects your privacy.\n\n'
            '• Local Game Progress: High scores, coin wallet totals, unlocked skins, '
            'daily rewards, missions, and preferences are stored locally on your device.\n\n'
            '• Advertising & Billing: Sky Rush uses Google AdMob for optional rewarded, '
            'banner, and interstitial ads, and Google Play Billing for optional in-app '
            'purchases. These Google SDKs may process device advertising IDs or transaction '
            'tokens per Google Play policies.\n\n'
            '• Zero Payment Credentials Stored: Payment cards and billing credentials '
            'are handled exclusively by Google Play and are never stored by Sky Rush.',
            style: AppTextStyles.body,
          ),
        ),
        actions: [
          CustomButton(
            label: 'GOT IT',
            height: 44,
            fontSize: 16,
            color: AppColors.mintGreen,
            shadowColor: AppColors.emeraldDark,
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ],
      ),
    );
  }

  void _showAboutDialog(BuildContext context, SettingsController settings) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardCream,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: AppColors.inkOutline, width: 3),
        ),
        title: const Text('About Sky Rush', style: AppTextStyles.heading),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Sky Rush is a fast, joyful 2D arcade flying game crafted with '
              'Flutter, Flame Engine, and GetX.',
              style: AppTextStyles.body,
            ),
            const SizedBox(height: 14),
            Text(
              'Version: ${AppConstants.appVersion}\n'
              'Best Score: ${settings.bestScore.value}\n'
              'Flights Completed: ${settings.totalGamesPlayed.value}',
              style: AppTextStyles.body.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
          ],
        ),
        actions: [
          CustomButton(
            label: 'CLOSE',
            height: 44,
            fontSize: 16,
            color: AppColors.skyBlue,
            shadowColor: AppColors.royalBlue,
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ],
      ),
    );
  }
}

class _EditPlayerNameDialog extends StatefulWidget {
  const _EditPlayerNameDialog({required this.settings});

  final SettingsController settings;

  @override
  State<_EditPlayerNameDialog> createState() => _EditPlayerNameDialogState();
}

class _EditPlayerNameDialogState extends State<_EditPlayerNameDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final current = widget.settings.localPlayerName.value;
    _controller = TextEditingController(
      text: current == 'Guest Pilot' ? '' : current,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final trimmed = _controller.text.trim();
    if (trimmed.length < 2) {
      setState(() {
        _errorText = 'Enter at least 2 characters.';
      });
      return;
    }
    final ok = await widget.settings.saveLocalPlayerName(trimmed);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _errorText = 'Please enter a valid name.';
      });
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.cardCream,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: AppColors.inkOutline, width: 3),
      ),
      title: const Text('Edit Player Name', style: AppTextStyles.heading),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('edit_name_dialog_input'),
            controller: _controller,
            maxLength: 20,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            onChanged: (_) {
              if (_errorText != null) {
                setState(() => _errorText = null);
              }
            },
            style: AppTextStyles.titleMedium,
            decoration: InputDecoration(
              hintText: 'Enter Your Name',
              counterText: '',
              filled: true,
              fillColor: Colors.white,
              errorText: _errorText,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            'CANCEL',
            style: AppTextStyles.body.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.textMuted,
            ),
          ),
        ),
        CustomButton(
          key: const Key('edit_name_dialog_save'),
          label: 'SAVE',
          height: 44,
          fontSize: 16,
          color: AppColors.mintGreen,
          shadowColor: AppColors.emeraldDark,
          onPressed: _save,
        ),
      ],
    );
  }
}

class _CartoonCard extends StatelessWidget {
  const _CartoonCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.cardCream,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.inkOutline, width: 3),
        boxShadow: const [
          BoxShadow(
            color: Color(0x361B2440),
            offset: Offset(0, 7),
            blurRadius: 0,
          ),
        ],
      ),
      child: child,
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    this.switchKey,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final Key? switchKey;
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: iconColor.withValues(alpha: 0.45), width: 1.5),
          ),
          child: Icon(icon, color: iconColor, size: 24),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppTextStyles.titleMedium),
              Text(
                subtitle,
                style: AppTextStyles.body.copyWith(fontSize: 12.5),
              ),
            ],
          ),
        ),
        Switch.adaptive(
          key: switchKey,
          value: value,
          activeTrackColor: AppColors.mintGreen,
          activeThumbColor: Colors.white,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: iconColor, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTextStyles.titleMedium),
                  Text(
                    subtitle,
                    style: AppTextStyles.body.copyWith(fontSize: 12.5),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textMuted,
              size: 28,
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 26),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: AppTextStyles.statNumber.copyWith(fontSize: 24),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: AppTextStyles.statLabel,
            ),
          ),
        ],
      ),
    );
  }
}
