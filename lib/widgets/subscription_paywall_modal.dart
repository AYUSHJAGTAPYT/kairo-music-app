import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/subscription_service.dart';

class SubscriptionPaywallModal extends StatefulWidget {
  final VoidCallback? onSubscribed;

  const SubscriptionPaywallModal({
    super.key,
    this.onSubscribed,
  });

  static Future<bool?> show(BuildContext context, {VoidCallback? onSubscribed}) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SubscriptionPaywallModal(onSubscribed: onSubscribed),
    );
  }

  @override
  State<SubscriptionPaywallModal> createState() => _SubscriptionPaywallModalState();
}

class _SubscriptionPaywallModalState extends State<SubscriptionPaywallModal> {
  final SubscriptionService _subService = SubscriptionService.instance;
  final TextEditingController _keyController = TextEditingController();
  StreamSubscription<UserSubscription>? _subStreamSubscription;

  String _deviceId = 'Loading...';
  String _selectedPlanCode = '3M';
  bool _isLoading = false;
  bool _isCheckingStatus = false;
  bool _showKeyInput = false;
  bool _hasDismissed = false;
  String? _statusError;

  @override
  void initState() {
    super.initState();
    _loadDeviceAndConfig();
    _subStreamSubscription = _subService.subscriptionStream.listen((updated) {
      if (updated.isActive && mounted && !_hasDismissed) {
        _hasDismissed = true;
        widget.onSubscribed?.call();
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('🎉 Kairo Premium Active! ${updated.planDisplayTitle}'),
            backgroundColor: const Color(0xFF1DB954),
          ),
        );
      } else if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _subStreamSubscription?.cancel();
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _loadDeviceAndConfig() async {
    final devId = await _subService.getDeviceId();
    await _subService.fetchPricingConfig();
    if (mounted) {
      setState(() {
        _deviceId = devId;
      });
    }
  }

  Future<void> _refreshStatus() async {
    setState(() {
      _isCheckingStatus = true;
      _statusError = null;
    });

    final sub = await _subService.refreshSubscriptionState();
    if (!mounted) return;

    setState(() {
      _isCheckingStatus = false;
    });

    if (sub.isActive) {
      if (!_hasDismissed) {
        _hasDismissed = true;
        widget.onSubscribed?.call();
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Kairo Premium Active! ${sub.planDisplayTitle} (${sub.formattedRemainingTime})'),
            backgroundColor: const Color(0xFF1DB954),
          ),
        );
      }
    } else if (_subService.isOffline) {
      setState(() {
        _statusError = 'You are offline. Reconnect to internet to sync your membership status.';
      });
    } else if (sub.state == SubscriptionState.revoked) {
      setState(() {
        _statusError = 'Device access is currently marked as REVOKED by Admin. Please message admin on WhatsApp.';
      });
    } else {
      setState(() {
        _statusError = 'Subscription not yet active on admin system. Please contact admin or enter key.';
      });
    }
  }

  Future<void> _redeemKey() async {
    final text = _keyController.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _isLoading = true;
      _statusError = null;
    });

    final result = await _subService.redeemVoucherCode(text);
    if (!mounted) return;

    setState(() {
      _isLoading = false;
    });

    if (result.success) {
      if (!_hasDismissed) {
        _hasDismissed = true;
        widget.onSubscribed?.call();
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.message),
            backgroundColor: const Color(0xFF1DB954),
          ),
        );
      }
    } else {
      setState(() {
        _statusError = result.message;
      });
    }
  }

  Future<void> _contactAdminViaWhatsApp() async {
    final pricing = _subService.pricing;
    final sub = _subService.currentSubscription;
    final isRevoked = sub?.state == SubscriptionState.revoked;

    int amount = pricing.price3m;
    if (_selectedPlanCode == '1M') amount = pricing.price1m;
    if (_selectedPlanCode == '2M') amount = pricing.price2m;
    if (_selectedPlanCode == '6M') amount = pricing.price6m;
    if (_selectedPlanCode == '1Y') amount = pricing.price1y;

    final phone = pricing.adminWhatsapp.replaceAll('+', '').replaceAll(' ', '');
    final String msgText;
    if (isRevoked) {
      msgText = 'Hello Admin, my Kairo access is showing REVOKED.\n\n'
          '• Device ID: $_deviceId\n'
          '• Previous Plan: ${sub?.planCode ?? _selectedPlanCode}\n\n'
          'Kindly review my account and help restore my Kairo access.';
    } else {
      msgText = 'Hello Admin, I want to activate/renew Kairo Premium!\n\n'
          '• Device ID: $_deviceId\n'
          '• Selected Plan: $_selectedPlanCode (₹$amount)\n\n'
          'Kindly activate my device or provide an activation key.';
    }

    final msg = Uri.encodeComponent(msgText);
    final waUrl = Uri.parse('https://wa.me/$phone?text=$msg');
    try {
      if (await canLaunchUrl(waUrl)) {
        await launchUrl(waUrl, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(waUrl, mode: LaunchMode.platformDefault);
      }
    } catch (_) {
      Clipboard.setData(ClipboardData(text: msgText));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Device details copied to clipboard. Share with admin directly.'),
            backgroundColor: Color(0xFF282828),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pricing = _subService.pricing;
    final sub = _subService.currentSubscription;
    final isRevoked = sub?.state == SubscriptionState.revoked;
    final isExpired = sub?.state == SubscriptionState.expired;

    return Container(
      height: MediaQuery.of(context).size.height * 0.90,
      decoration: const BoxDecoration(
        color: Color(0xFF121212),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Drag handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFF535353),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Main Scrollable Content
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Revoked or Expired Header Badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: isRevoked
                          ? const Color(0xFFE91429).withValues(alpha: 0.15)
                          : (isExpired
                              ? Colors.white12
                              : const Color(0xFF1ED760).withValues(alpha: 0.15)),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isRevoked
                              ? Icons.block_rounded
                              : (isExpired ? Icons.hourglass_disabled_rounded : Icons.star_rounded),
                          color: isRevoked
                              ? const Color(0xFFE91429)
                              : (isExpired ? const Color(0xFFB3B3B3) : const Color(0xFF1ED760)),
                          size: 13,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isRevoked
                              ? 'ACCESS REVOKED BY ADMIN'
                              : (isExpired ? 'SUBSCRIPTION EXPIRED' : 'KAIRO PREMIUM REQUIRED'),
                          style: TextStyle(
                            color: isRevoked
                                ? const Color(0xFFE91429)
                                : (isExpired ? const Color(0xFFB3B3B3) : const Color(0xFF1ED760)),
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Title
                  Text(
                    isRevoked
                        ? 'Membership Suspended'
                        : (isExpired ? 'Subscription Inactive' : 'Experience Music Without Limits'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Montserrat',
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 6),

                  // Description
                  Text(
                    isRevoked
                        ? 'Device access has been revoked by the administrator. Contact admin on WhatsApp below to resolve or restore your membership.'
                        : (isExpired
                            ? 'Your subscription duration has ended. Choose a renewal plan below or message admin to reactivate playback.'
                            : 'This device requires an active subscription to stream full songs, enable high fidelity audio, and access background listening.'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFB3B3B3),
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Dedicated Revocation Attention Banner
                  if (isRevoked) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF242424),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE91429).withValues(alpha: 0.4)),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.warning_amber_rounded, color: Color(0xFFE91429), size: 20),
                          SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Action Required: Contact Admin',
                                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'Your access was paused or revoked by the server administrator. Tap "CONTACT ADMIN ON WHATSAPP" below to get your account unrevoked or re-activated.',
                                  style: TextStyle(color: Color(0xFFB3B3B3), fontSize: 12, height: 1.3),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Device ID & QR Code Card (Spotify elevated 0xFF242424)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF242424),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.08),
                        width: 1.0,
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.qr_code_2_rounded, color: Color(0xFF1ED760), size: 18),
                            const SizedBox(width: 8),
                            const Text(
                              'DEVICE ACTIVATION QR CODE',
                              style: TextStyle(
                                color: Color(0xFFB3B3B3),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.8,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              _deviceId.isNotEmpty ? 'READY' : 'SCAN',
                              style: const TextStyle(
                                color: Color(0xFF1ED760),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // QR Code inside rounded white container
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: QrImageView(
                            data: _deviceId,
                            version: QrVersions.auto,
                            size: 130,
                            backgroundColor: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Monospace Device ID with Copy Button
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF181818),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                _deviceId,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'monospace',
                                  letterSpacing: 0.8,
                                ),
                              ),
                              const SizedBox(width: 10),
                              GestureDetector(
                                onTap: () {
                                  Clipboard.setData(ClipboardData(text: _deviceId));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Device ID copied to clipboard'),
                                      duration: Duration(seconds: 2),
                                      backgroundColor: Color(0xFF242424),
                                    ),
                                  );
                                },
                                child: const Icon(Icons.copy_rounded, color: Color(0xFF1ED760), size: 18),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Show this QR to admin or share your Device ID to activate your plan.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Color(0xFF888888), fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Shared Premium Perks Included in All Plans
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF242424),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.08),
                        width: 1.0,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'WHY JOIN PREMIUM',
                          style: TextStyle(
                            color: Color(0xFF1ED760),
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _buildPerkRow(Icons.music_note_rounded, 'Unlimited on-demand music playback'),
                        _buildPerkRow(Icons.graphic_eq_rounded, 'Lossless Audio (320 kbps High Fidelity)'),
                        _buildPerkRow(Icons.download_for_offline_rounded, 'Offline Playlist Downloads & Storage'),
                        _buildPerkRow(Icons.block_rounded, '100% Ad-Free listening & Unlimited skips'),
                        _buildPerkRow(Icons.headphones_rounded, 'Background Lockscreen & Earbud Controls'),
                      ],
                    ),
                  ),

                  // Plans Selection Section
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'AVAILABLE PLANS',
                      style: TextStyle(
                        color: Color(0xFFB3B3B3),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Plan Options Grid / Cards
                  _buildPlanOption('1M', '1 Month', pricing.price1m, '30 Days • Single listener'),
                  const SizedBox(height: 8),
                  _buildPlanOption('2M', '2 Months (Duo)', pricing.price2m, '60 Days • Value tier'),
                  const SizedBox(height: 8),
                  _buildPlanOption('3M', '3 Months Plan', pricing.price3m, '90 Days • Most Popular', isPopular: true),
                  const SizedBox(height: 8),
                  _buildPlanOption('6M', '6 Months Plan', pricing.price6m, '180 Days • Save 22%'),
                  const SizedBox(height: 8),
                  _buildPlanOption('1Y', '1 Year Annual', pricing.price1y, '365 Days • Best Value (Save 32%)'),
                  const SizedBox(height: 16),

                  // Error notice if any
                  if (_statusError != null) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF242424),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFE91429).withValues(alpha: 0.5)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline, color: Color(0xFFE91429), size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _statusError!,
                              style: const TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // License Key Input Toggle / Form
                  if (!_showKeyInput)
                    Center(
                      child: GestureDetector(
                        onTap: () => setState(() => _showKeyInput = true),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8.0),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.vpn_key_outlined, color: Color(0xFF1ED760), size: 16),
                              SizedBox(width: 6),
                              Text(
                                'Have an activation key? Enter here',
                                style: TextStyle(color: Color(0xFF1ED760), fontSize: 13, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF242424),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'ENTER LICENSE KEY',
                            style: TextStyle(color: Color(0xFFB3B3B3), fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _keyController,
                            style: const TextStyle(color: Colors.white, fontSize: 14, fontFamily: 'monospace'),
                            decoration: InputDecoration(
                              hintText: 'e.g. SP-3M-20261130-A1B2C3D4',
                              hintStyle: const TextStyle(color: Color(0xFF757575), fontSize: 12),
                              filled: true,
                              fillColor: const Color(0xFF181818),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: Color(0xFF1ED760)),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            height: 42,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF1ED760),
                                foregroundColor: Colors.black,
                                elevation: 0,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(21)),
                              ),
                              onPressed: _isLoading ? null : _redeemKey,
                              child: _isLoading
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                                    )
                                  : const Text(
                                      'ACTIVATE KEY NOW',
                                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),

          // Bottom Action Bar
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            decoration: BoxDecoration(
              color: const Color(0xFF121212),
              border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.08), width: 1)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Primary Action: Contact Admin via WhatsApp
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isRevoked ? const Color(0xFFE91429) : const Color(0xFF1ED760),
                      foregroundColor: isRevoked ? Colors.white : Colors.black,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    ),
                    onPressed: _contactAdminViaWhatsApp,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          isRevoked
                              ? 'CONTACT ADMIN TO RESTORE ACCESS'
                              : 'CONTINUE ON WHATSAPP',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                // Secondary Action: Refresh / Check Live Status
                SizedBox(
                  width: double.infinity,
                  height: 40,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    ),
                    onPressed: _isCheckingStatus ? null : _refreshStatus,
                    child: _isCheckingStatus
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : Text(
                            isRevoked
                                ? 'CHECK RESTORATION STATUS'
                                : 'Already Paid? Check Status',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlanOption(String code, String title, int price, String tag, {bool isPopular = false}) {
    final isSelected = _selectedPlanCode == code;

    return GestureDetector(
      onTap: () => setState(() => _selectedPlanCode = code),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF2A2A2A) : const Color(0xFF242424),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? const Color(0xFF1ED760) : Colors.white.withValues(alpha: 0.08),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            // Radio circle
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? const Color(0xFF1ED760) : Colors.transparent,
                border: Border.all(
                  color: isSelected ? const Color(0xFF1ED760) : Colors.white38,
                  width: 1.8,
                ),
              ),
              child: isSelected
                  ? const Center(
                      child: Icon(Icons.check, size: 12, color: Colors.black),
                    )
                  : null,
            ),
            const SizedBox(width: 12),

            // Plan Title & Tag
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                        ),
                      ),
                      if (isPopular) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1ED760),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'POPULAR',
                            style: TextStyle(color: Colors.black, fontSize: 8, fontWeight: FontWeight.w900),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    tag,
                    style: const TextStyle(color: Color(0xFF888888), fontSize: 11),
                  ),
                ],
              ),
            ),

            // Price in INR ₹
            Text(
              '₹$price',
              style: TextStyle(
                color: isSelected ? const Color(0xFF1ED760) : Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPerkRow(IconData icon, String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF1ED760), size: 16),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}
