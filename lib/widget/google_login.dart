import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import '../db/base_sqlite.dart';
import '../model/user_model.dart';
import '../screems/news/news.dart';
import '../widget/user_provider.dart';
import 'dart:convert';
import 'dart:io' show Platform;

// ID CLIENT WEB (SERVER_CLIENT_ID)
// C'EST OBLIGATOIRE pour obtenir l'ID token à envoyer à votre backend.
// Doit correspondre à l'ID client de type "Application Web" de votre Google Cloud Console.
const String _SERVER_CLIENT_ID = '187515087001-ti3f89lqaacl0hsagicideq5bjkfve7s.apps.googleusercontent.com';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool isLoading = false;
  final DatabaseHelper dbHelper = DatabaseHelper();

  late GoogleSignIn _googleSignIn;

  @override
  void initState() {
    super.initState();

    // CORRECTION MAJEURE: Réintégration du serverClientId pour l'obtention du idToken
    _googleSignIn = GoogleSignIn( // <-- CHANGEMENT ICI
      scopes: ['email', 'profile'],
      serverClientId: _SERVER_CLIENT_ID,
    );
  }


  void _showError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _googleLogin() async {
    if (isLoading) return;
    setState(() => isLoading = true);

    try {
      print(">>> 1. Lancement de la connexion Google...");

      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      print(">>> 2. GoogleSignInAccount récupéré: $googleUser");

      if (googleUser == null) {
        _showError("Connexion Google annulée.");
        print(">>> ⚠️ Connexion annulée par l'utilisateur.");
        return; // Annulé
      }

      final GoogleSignInAuthentication googleAuth = await googleUser.authentication;
      print(">>> 3. GoogleSignInAuthentication: $googleAuth");

      final String? idToken = googleAuth.idToken;
      print(">>> 4. ID Token obtenu: ${idToken != null ? 'OK' : 'NULL'}");

      if (idToken == null) {
        _showError("Impossible de récupérer le token Google (idToken est null).");
        print(">>> ⚠️ idToken est null. Vérifiez le serverClientId ou la configuration Android.");
        return;
      }

      // --- Appel API Backend ---
      // L'URL 10.0.2.2 est correcte pour l'émulateur Android
      final String apiUrl = "http://10.0.2.2:8000/api/google-login/";
      print(">>> 5. Appel API vers: $apiUrl");

      final response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
        body: jsonEncode({'id_token': idToken}),
      );

      print(">>> 6. Réponse API: Code ${response.statusCode}");
      print(">>> 7. Body Réponse API: ${response.body}");

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final userData = data['user'];
        final token = data['token'];

        User user = User(
          id: userData['id'] ?? 0,
          first_name: userData['first_name'] ?? '',
          last_name: userData['last_name'] ?? '',
          username: userData['username'] ?? '',
          email: userData['email'] ?? '',
          password: '',
          isFirstLogin: userData['is_first_login'] is int ? userData['is_first_login'] == 1 : userData['is_first_login'] ?? false,
          photo: userData['photo'] ?? '',
          token: token,
        );

        // Mise à jour de l'état local
        Provider.of<UserProvider>(context, listen: false).setUser(user);
        await dbHelper.insertOrUpdateUser(user);

        print(">>> ✅ Connexion réussie. Utilisateur: ${user.email}");

        if (mounted) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (context) => const News()),
                (route) => false,
          );
        }
      } else {
        // Erreur côté serveur (4xx, 5xx)
        String errorMessage = response.body.isNotEmpty ? jsonDecode(response.body)['error'] ?? 'Erreur inconnue' : 'Réponse vide';
        _showError("Erreur API (${response.statusCode}): $errorMessage");
        print(">>> ❌ Erreur API: Code ${response.statusCode} - $errorMessage");
      }
    } catch (e, stacktrace) {
      // Erreur au niveau de la plateforme (comme le code 10) ou du réseau
      _showError("Erreur fatale: ${e.toString()}");
      print(">>> ❌ ERREUR FATALE (Google Sign-In ou Réseau) : $e");
      print("Stacktrace: $stacktrace");
    } finally {
      if (mounted) setState(() => isLoading = false);
      print(">>> Fin de la tentative de connexion Google.");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Connexion')),
      body: Center(
        child: isLoading
            ? const CircularProgressIndicator()
            : ElevatedButton(
          onPressed: _googleLogin,
          child: const Text("Se connecter avec Google"),
        ),
      ),
    );
  }
}