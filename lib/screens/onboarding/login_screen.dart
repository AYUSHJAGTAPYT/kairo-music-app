import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/user_session_provider.dart';
import 'signup_flow_screens.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final TextEditingController _emailOrUser = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _obscure = true;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailOrUser.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _handleLogin() async {
    final input = _emailOrUser.text.trim();
    if (input.isEmpty) {
      setState(() => _errorMessage = "Please enter your username or email.");
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await ref.read(currentUserProvider.notifier).login(
        input,
        _passwordController.text,
      );
      if (mounted) {
        final active = ref.read(currentUserProvider).value;
        final phoneDigits = (active?.phoneNumber ?? '').replaceAll(RegExp(r'\D'), '');
        if (active != null && phoneDigits.length < 10) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => SignupPhoneScreen(
                email: active.email,
                name: active.name,
                isPostLoginBinding: true,
              ),
            ),
          );
        } else {
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        final cleanMsg = e.toString().replaceAll('Exception: ', '').trim();
        _errorMessage = cleanMsg.isNotEmpty ? cleanMsg : "Log in failed. Please check your credentials or sign up.";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final existingAccounts = ref.watch(allAccountsProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white, size: 24),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 8.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "Log in",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  fontFamily: 'Montserrat',
                  letterSpacing: -0.5,
                ),
              ),

              const SizedBox(height: 24),

              // Quick account switch chips if there are saved accounts on device
              if (existingAccounts.isNotEmpty) ...[
                const Text(
                  "Recent accounts on this device",
                  style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 48,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: existingAccounts.length,
                    separatorBuilder: (ctx, i) => const SizedBox(width: 8),
                    itemBuilder: (context, idx) {
                      final acc = existingAccounts[idx];
                      return ActionChip(
                        backgroundColor: const Color(0xFF282828),
                        avatar: CircleAvatar(
                          backgroundColor: Color(acc.avatarColorValue),
                          child: Text(
                            acc.avatarInitial,
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                        ),
                        label: Text(acc.name, style: const TextStyle(color: Colors.white, fontSize: 13)),
                        onPressed: () {
                          _emailOrUser.text = acc.email;
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 20),
              ],

              // Email, username, or phone
              const Text(
                "Email, username, or mobile number",
                style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF3E3E3E),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: TextField(
                  controller: _emailOrUser,
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                  cursorColor: const Color(0xFF1ED760),
                  decoration: const InputDecoration(
                    contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    border: InputBorder.none,
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // Password
              const Text(
                "Password",
                style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF3E3E3E),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: TextField(
                  controller: _passwordController,
                  obscureText: _obscure,
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                  cursorColor: const Color(0xFF1ED760),
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    border: InputBorder.none,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                        color: Colors.white70,
                      ),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
              ),

              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                Text(
                  _errorMessage!,
                  style: const TextStyle(color: Color(0xFFE91429), fontSize: 13),
                ),
              ],

              const SizedBox(height: 36),

              // Log in Button
              Center(
                child: SizedBox(
                  width: 140,
                  height: 48,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    onPressed: _isLoading ? null : _handleLogin,
                    child: _isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2.5),
                          )
                        : const Text(
                            "Log in",
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // Log in without password
              Center(
                child: TextButton(
                  onPressed: () {
                    final email = _emailOrUser.text.trim();
                    if (email.isNotEmpty) {
                      _handleLogin();
                    }
                  },
                  child: const Text(
                    "Log in without password",
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
