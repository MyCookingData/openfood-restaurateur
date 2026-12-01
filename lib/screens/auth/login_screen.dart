import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../theme/app_theme.dart';
import '../../widgets/glass_container.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  String _errorMessage = '';
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    final email = _emailController.text.trim();
    final password = _passwordController.text;

    try {
      if (email.isEmpty || password.isEmpty) {
        throw Exception("Veuillez remplir tous les champs.");
      }

      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      // The AuthWrapper in main.dart will automatically detect the sign-in
      // and redirect to RestaurateurVerificationScreen which handles role checks.
    } on FirebaseAuthException catch (e) {
      String msg;
      switch (e.code) {
        case 'invalid-credential':
        case 'wrong-password':
          msg = 'Email ou mot de passe incorrect.';
          break;
        case 'user-not-found':
          msg = 'Aucun compte restaurateur trouvé avec cet e-mail.';
          break;
        case 'invalid-email':
          msg = "L'adresse e-mail n'est pas valide.";
          break;
        case 'user-disabled':
          msg = 'Ce compte a été désactivé par un administrateur.';
          break;
        case 'too-many-requests':
          msg = 'Trop de tentatives échouées. Réessayez plus tard.';
          break;
        default:
          msg = e.message ?? "Erreur d'authentification (${e.code}).";
      }
      if (mounted) {
        setState(() => _errorMessage = msg);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showForgotPasswordDialog() async {
    final resetEmailCtrl = TextEditingController(text: _emailController.text.trim());
    String? dialogError;
    bool isSending = false;

    final sentEmail = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> submit() async {
            final email = resetEmailCtrl.text.trim().toLowerCase();
            final validEmail = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
            if (!validEmail) {
              setDialogState(() => dialogError = 'Veuillez saisir une adresse e-mail valide.');
              return;
            }

            setDialogState(() {
              isSending = true;
              dialogError = null;
            });

            try {
              await FirebaseAuth.instance.setLanguageCode('fr');
              await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
              if (ctx.mounted) {
                Navigator.of(ctx).pop(email);
              }
            } on FirebaseAuthException catch (e) {
              String msg;
              switch (e.code) {
                case 'invalid-email':
                  msg = "L'adresse e-mail n'est pas valide.";
                  break;
                case 'user-not-found':
                  msg = 'Aucun compte restaurateur trouvé avec cet e-mail.';
                  break;
                case 'too-many-requests':
                  msg = 'Trop de demandes consécutives. Réessayez dans quelques minutes.';
                  break;
                case 'network-request-failed':
                  msg = 'Erreur réseau. Vérifiez votre connexion internet.';
                  break;
                default:
                  msg = e.message ?? "Impossible d'envoyer l'e-mail de réinitialisation.";
              }
              if (ctx.mounted) {
                setDialogState(() {
                  isSending = false;
                  dialogError = msg;
                });
              }
            } catch (e) {
              if (ctx.mounted) {
                setDialogState(() {
                  isSending = false;
                  dialogError = 'Erreur : $e';
                });
              }
            }
          }

          return AlertDialog(
            backgroundColor: AppTheme.darkBackground,
            title: const Row(
              children: [
                Icon(Icons.lock_reset, color: AppTheme.emeraldGreen),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Mot de passe oublié',
                    style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Saisissez l\'adresse e-mail de votre compte restaurateur pour recevoir un lien de réinitialisation.',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: resetEmailCtrl,
                    enabled: !isSending,
                    keyboardType: TextInputType.emailAddress,
                    autofocus: resetEmailCtrl.text.trim().isEmpty,
                    onSubmitted: (_) => isSending ? null : submit(),
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'Email',
                      labelStyle: const TextStyle(color: Colors.white54),
                      prefixIcon: const Icon(Icons.email, color: Colors.white54),
                      enabledBorder: OutlineInputBorder(
                        borderSide: const BorderSide(color: Colors.white24),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: const BorderSide(color: AppTheme.emeraldGreen),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  if (dialogError != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      dialogError!,
                      style: const TextStyle(color: Colors.redAccent, fontSize: 12.5),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSending ? null : () => Navigator.of(ctx).pop(),
                child: const Text('Annuler'),
              ),
              ElevatedButton(
                onPressed: isSending ? null : submit,
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.emeraldGreen),
                child: isSending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Text('Envoyer le lien', style: TextStyle(color: Colors.white)),
              ),
            ],
          );
        },
      ),
    );

    resetEmailCtrl.dispose();

    if (sentEmail != null && sentEmail.isNotEmpty && mounted) {
      if (_emailController.text.trim().isEmpty) {
        _emailController.text = sentEmail;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Si un compte restaurateur correspond à "$sentEmail", un e-mail de réinitialisation vient d\'être envoyé. Pensez à vérifier vos spams.',
          ),
          backgroundColor: AppTheme.emeraldGreen,
          duration: const Duration(seconds: 5),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [AppTheme.darkBackground, AppTheme.lighterDarkBackground],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          )
        ),
        child: Center(
          child: SizedBox(
            width: 450,
            child: GlassContainer(
              padding: const EdgeInsets.all(40),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.storefront, color: AppTheme.emeraldGreen, size: 70),
                  const SizedBox(height: 16),
                  const Text(
                    'Espace Restaurateur',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Connectez-vous pour gérer vos commandes',
                    style: TextStyle(color: Colors.white54),
                  ),
                  const SizedBox(height: 32),
                  if (_errorMessage.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: Colors.redAccent, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage,
                              style: const TextStyle(color: Colors.redAccent),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                  TextField(
                    controller: _emailController,
                    textInputAction: TextInputAction.next,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'Email',
                      labelStyle: const TextStyle(color: Colors.white54),
                      prefixIcon: const Icon(Icons.email, color: Colors.white54),
                      enabledBorder: OutlineInputBorder(
                        borderSide: const BorderSide(color: Colors.white24),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: const BorderSide(color: AppTheme.emeraldGreen),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    onSubmitted: (_) => _login(),
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'Mot de passe',
                      labelStyle: const TextStyle(color: Colors.white54),
                      prefixIcon: const Icon(Icons.lock, color: Colors.white54),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword ? Icons.visibility : Icons.visibility_off,
                          color: Colors.white54,
                        ),
                        onPressed: () {
                          setState(() {
                            _obscurePassword = !_obscurePassword;
                          });
                        },
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderSide: const BorderSide(color: Colors.white24),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: const BorderSide(color: AppTheme.emeraldGreen),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _isLoading ? null : _showForgotPasswordDialog,
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.emeraldGreen,
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Mot de passe oublié ?',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _login,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.emeraldGreen,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : const Text(
                              'Se connecter',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
