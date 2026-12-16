import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/demo_seed.dart';
import 'services/local_store.dart';
import 'services/wallet_gateway.dart';
import 'state/coop_state.dart';

/// API_URL peut être remplacée avec --dart-define pour un appareil physique.
const _apiUrlOverride = String.fromEnvironment('API_URL');
const coopWalletId = String.fromEnvironment('COOP_WALLET_ID');
const walletApiKey = String.fromEnvironment('WALLET_API_KEY');
const _demoData = bool.fromEnvironment('DEMO_DATA');
const _apiKeyPreference = 'wallet_api_key';

String get apiUrl {
  if (_apiUrlOverride.isNotEmpty) return _apiUrlOverride;
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    return 'http://localhost:3001';
  }
  return 'http://10.0.2.2:3001';
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final savedKey = walletApiKey.isNotEmpty ? walletApiKey : (prefs.getString(_apiKeyPreference) ?? '');
  runApp(CoopBootstrap(prefs: prefs, initialApiKey: savedKey));
}

/// Crée l'état de l'application pour une clé donnée, avec les données de démonstration si demandées.
Future<CoopState> createCoopState(String apiKey) async {
  final state = CoopState(
    store: SharedPrefsStore(),
    gateway: HttpWalletGateway(baseUrl: apiUrl, apiKey: apiKey),
    coopWalletId: coopWalletId,
  );
  await state.load();
  if (_demoData && state.producers.isEmpty && state.collections.isEmpty) {
    await seedDemoData(state);
  }
  state.startAutoSync();
  return state;
}

/// Choisit l'écran d'entrée : connexion si aucune clé n'est connue, sinon l'application.
class CoopBootstrap extends StatefulWidget {
  const CoopBootstrap({super.key, required this.prefs, required this.initialApiKey});

  final SharedPreferences prefs;
  final String initialApiKey;

  @override
  State<CoopBootstrap> createState() => _CoopBootstrapState();
}

class _CoopBootstrapState extends State<CoopBootstrap> {
  CoopState? _state;

  @override
  void initState() {
    super.initState();
    if (widget.initialApiKey.isNotEmpty) {
      createCoopState(widget.initialApiKey).then((state) {
        if (mounted) setState(() => _state = state);
      });
    }
  }

  @override
  void dispose() {
    _state?.dispose();
    super.dispose();
  }

  /// Vérifie la clé auprès de l'API quand le compte de la caisse est connu.
  /// Sans réseau, la clé est acceptée et la vérification se fera à la première synchronisation.
  Future<String?> _login(String apiKey) async {
    final state = await createCoopState(apiKey);
    if (coopWalletId.isNotEmpty) {
      try {
        await state.gateway.history(coopWalletId);
      } on WalletApiException catch (e) {
        if (e.statusCode == 401 || e.statusCode == 403) {
          state.dispose();
          return 'Clé refusée par le serveur. Vérifiez-la auprès de la coopérative.';
        }
      } catch (_) {
        // Pas de réseau : on garde la clé, elle sera testée à la synchronisation
      }
    }
    await widget.prefs.setString(_apiKeyPreference, apiKey);
    if (mounted) setState(() => _state = state);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    if (state == null) {
      return MaterialApp(
        title: 'Coop Agricole',
        debugShowCheckedModeBanner: false,
        theme: coopTheme(),
        home: widget.initialApiKey.isNotEmpty
            ? const Scaffold(body: Center(child: CircularProgressIndicator()))
            : LoginScreen(onSubmit: _login),
      );
    }
    return CoopApp(state: state);
  }
}

/// Thème de l'application : un seul point de réglage pour les couleurs et la typographie.
ThemeData coopTheme() => ThemeData(
      colorSchemeSeed: const Color(0xFF2E7D32),
      useMaterial3: true,
    );

class CoopApp extends StatelessWidget {
  const CoopApp({super.key, required this.state});

  final CoopState state;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Coop Agricole',
      debugShowCheckedModeBanner: false,
      theme: coopTheme(),
      home: HomeScreen(state: state),
    );
  }
}
