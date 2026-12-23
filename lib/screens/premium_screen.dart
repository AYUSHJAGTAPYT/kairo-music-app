import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/subscription_service.dart';

class PremiumScreen extends ConsumerStatefulWidget {
  const PremiumScreen({super.key});

  @override
  ConsumerState<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends ConsumerState<PremiumScreen> {
  final SubscriptionService _subService = SubscriptionService.instance;
  final TextEditingController _keyController = TextEditingController();

  String _deviceId = 'Loading...';
  String _selectedPlanCode = '3M';
  bool _isLoading = false;
  bool _isCheckingStatus = false;
  bool _showKeyInput = false;
  String? _statusError;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final devId = await _subService.getDeviceId();
    if (mounted) {
      setState(() {
        _deviceId = devId;
      });
    }
    await _subService.fetchPricingConfig();
    await _subService.refreshSubscriptionState();
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _refreshStatus() async {
    HapticFeedback.mediumImpact();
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Kairo Premium Active! ${sub.planDisplayTitle} (${sub.formattedRemainingTime})'),
          backgroundColor: const Color(0xFF1ED760),
          duration: const Duration(seconds: 2),
        ),
      );
    } else {
      setState(() {
        _statusError = 'Subscription not active on admin system yet.';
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
      HapticFeedback.mediumImpact();
      _keyController.clear();
      setState(() => _showKeyInput = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: const Color(0xFF1ED760),
          duration: const Duration(seconds: 2),
        ),
      );
    } else {
      setState(() {
        _statusError = result.message;
      });
    }
  }

  Future<void> _contactAdminViaWhatsApp() async {
    final pricing = _subService.pricing;
    int amount = pricing.price3m;
    if (_selectedPlanCode == '1M') amount = pricing.price1m;
    if (_selectedPlanCode == '2M') amount = pricing.price2m;
    if (_selectedPlanCode == '6M') amount = pricing.price6m;
    if (_selectedPlanCode == '1Y') amount = pricing.price1y;

    final phone = pricing.adminWhatsapp.replaceAll('+', '').replaceAll(' ', '');
    final msg = Uri.encodeComponent(
      'Hello Admin, I want to activate Kairo Premium!\n\n'
      '• Device ID: $_deviceId\n'
      '• Plan: $_selectedPlanCode (₹$amount)\n\n'
      'Please activate my account.',
    );

    final waUrl = Uri.parse('https://wa.me/$phone?text=$msg');
    try {
      if (await canLaunchUrl(waUrl)) {
        await launchUrl(waUrl, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(waUrl, mode: LaunchMode.platformDefault);
      }
    } catch (_) {
      Clipboard.setData(ClipboardData(text: 'Device ID: $_deviceId, Plan: $_selectedPlanCode'));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Device details copied to clipboard. Share with admin directly.'),
            backgroundColor: Color(0xFF242424),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<UserSubscription>(
      stream: _subService.subscriptionStream,
      initialData: _subService.currentSubscription,
      builder: (context, snapshot) {
        final sub = snapshot.data ?? _subService.currentSubscription;
        final isActive = sub != null && sub.isActive;
        final pricing = _subService.pricing;

        return Scaffold(
          backgroundColor: const Color(0xFF121212),
          appBar: AppBar(
            backgroundColor: const Color(0xFF121212),
            elevation: 0,
            title: const Text(
              'Premium',
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.bold,
                fontFamily: 'Montserrat',
                letterSpacing: -0.5,
              ),
            ),
            actions: [
              IconButton(
                icon: _isCheckingStatus
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.sync_rounded, color: Colors.white70, size: 22),
                tooltip: 'Sync Status',
                onPressed: _refreshStatus,
              ),
            ],
          ),
          body: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Active Subscription Card OR Inactive Header
                if (isActive)
                  _buildActiveStatusCard(sub)
                else
                  _buildInactiveHeaderCard(pricing, sub),

                const SizedBox(height: 20),

                // Device Activation & Scanner QR Card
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
                                    backgroundColor: Color(0xFF242424),
                                    duration: Duration(seconds: 2),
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
                const SizedBox(height: 20),

                // Why Join Premium Card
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
                const SizedBox(height: 20),

                // Available Plans Section
                const Text(
                  'AVAILABLE PLANS',
                  style: TextStyle(
                    color: Color(0xFFB3B3B3),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 10),

                _buildPlanCard('1M', '1 Month', pricing.price1m, '30 Days • Single listener'),
                const SizedBox(height: 8),
                _buildPlanCard('2M', '2 Months (Duo)', pricing.price2m, '60 Days • Value tier'),
                const SizedBox(height: 8),
                _buildPlanCard('3M', '3 Months Plan', pricing.price3m, '90 Days • Most Popular', isPopular: true),
                const SizedBox(height: 8),
                _buildPlanCard('6M', '6 Months Plan', pricing.price6m, '180 Days • Save 22%'),
                const SizedBox(height: 8),
                _buildPlanCard('1Y', '1 Year Annual', pricing.price1y, '365 Days • Best Value (Save 32%)'),
                const SizedBox(height: 20),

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
                  const SizedBox(height: 16),
                ],

                // Contact Admin Button (Full width Spotify pill button)
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1ED760),
                      foregroundColor: Colors.black,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    ),
                    onPressed: _contactAdminViaWhatsApp,
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.chat_bubble_outline_rounded, size: 18, color: Colors.black),
                        SizedBox(width: 8),
                        Text(
                          'CONTINUE ON WHATSAPP',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, letterSpacing: 0.3),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Key Redemption Section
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
                                : const Text('ACTIVATE NOW', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                          ),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 120), // Bottom padding for mini-player & nav
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildActiveStatusCard(UserSubscription sub) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF242424),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF1ED760).withValues(alpha: 0.35),
          width: 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF1ED760).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'CURRENT PLAN',
                  style: TextStyle(
                    color: Color(0xFF1ED760),
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              const Spacer(),
              const Icon(Icons.verified_rounded, color: Color(0xFF1ED760), size: 20),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            sub.planDisplayTitle,
            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold, fontFamily: 'Montserrat'),
          ),
          const SizedBox(height: 4),
          Text(
            '${sub.formattedRemainingTime} • Expires: ${sub.expiryDate != null ? "${sub.expiryDate!.day}/${sub.expiryDate!.month}/${sub.expiryDate!.year}" : "N/A"}',
            style: const TextStyle(
              color: Color(0xFF1ED760),
              fontSize: 12,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 12),
          Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),
          const SizedBox(height: 10),
          _buildPerkRow(Icons.check_circle_outline, 'Unlimited on-demand music playback'),
          _buildPerkRow(Icons.check_circle_outline, '320 kbps High-Fidelity Pristine Audio'),
          _buildPerkRow(Icons.check_circle_outline, 'Offline Playlist Downloads'),
          _buildPerkRow(Icons.check_circle_outline, 'No ads or interruptions'),
        ],
      ),
    );
  }

  Widget _buildInactiveHeaderCard(PlanPriceInfo pricing, UserSubscription? sub) {
    final isRevoked = sub?.state == SubscriptionState.revoked;

    if (isRevoked) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF242424),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: const Color(0xFFE91429).withValues(alpha: 0.4),
            width: 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE91429).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'ACCESS PAUSED',
                    style: TextStyle(color: Color(0xFFE91429), fontSize: 9, fontWeight: FontWeight.w900),
                  ),
                ),
                const Spacer(),
                const Icon(Icons.error_outline_rounded, color: Color(0xFFE91429), size: 20),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Account Access Paused',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold, fontFamily: 'Montserrat'),
            ),
            const SizedBox(height: 4),
            const Text(
              'Your access on this device has been paused by the administrator. Contact admin on WhatsApp to restore your membership or enter a new key.',
              style: TextStyle(color: Color(0xFFB3B3B3), fontSize: 12, height: 1.3),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 38,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFE91429),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(19)),
                      ),
                      onPressed: () {
                        final phone = pricing.adminWhatsapp.replaceAll('+', '').replaceAll(' ', '');
                        final msg = Uri.encodeComponent(
                          'Hello Admin, my Kairo access is showing PAUSED.\n'
                          'Device ID: $_deviceId\n'
                          'Kindly help me restore my account.',
                        );
                        launchUrl(Uri.parse('https://wa.me/$phone?text=$msg'), mode: LaunchMode.externalApplication);
                      },
                      child: const Text('Contact Admin', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 38,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(19)),
                    ),
                    onPressed: _refreshStatus,
                    child: const Text('Check Status', style: TextStyle(color: Colors.white, fontSize: 12)),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Container(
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white12,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'CURRENT PLAN: FREE',
                  style: TextStyle(color: Colors.white70, fontSize: 9, fontWeight: FontWeight.bold, letterSpacing: 0.6),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Get Premium for ad-free music',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
              fontFamily: 'Montserrat',
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Enjoy non-stop listening, lossless 320kbps audio, and offline downloads without interruptions.',
            style: TextStyle(color: Color(0xFFB3B3B3), fontSize: 12, height: 1.35),
          ),
        ],
      ),
    );
  }

  Widget _buildPerkRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF1ED760), size: 16),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlanCard(String code, String title, int price, String desc, {bool isPopular = false}) {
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
              child: isSelected ? const Icon(Icons.check, size: 12, color: Colors.black) : null,
            ),
            const SizedBox(width: 12),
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
                  Text(desc, style: const TextStyle(color: Color(0xFF888888), fontSize: 11)),
                ],
              ),
            ),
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
}
