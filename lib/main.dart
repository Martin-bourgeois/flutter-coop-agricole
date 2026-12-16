import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'services/demo_seed.dart';
import 'services/local_store.dart';
import 'services/wallet_gateway.dart';
import 'state/coop_state.dart';

/// API_URL peut être remplacée avec --dart-define pour un appareil physique.
const _apiUrlOverride = String.fromEnvironment('API_URL');
const coopWalletId = String.fromEnvironment('COOP_WALLET_ID');
const walletApiKey = String.fromEnvironment('WALLET_API_KEY');
const _demoData = bool.fromEnvironment('DEMO_DATA');

String get apiUrl {
  if (_apiUrlOverride.isNotEmpty) return _apiUrlOverride;
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    return 'http://localhost:3001';
  }
  return 'http://10.0.2.2:3001';
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = CoopState(
    store: SharedPrefsStore(),
    gateway: HttpWalletGateway(baseUrl: apiUrl, apiKey: walletApiKey),
    coopWalletId: coopWalletId,
  );
  await state.load();
  if (_demoData && state.producers.isEmpty && state.collections.isEmpty) {
    await seedDemoData(state);
  }
  state.startAutoSync();
  runApp(CoopApp(state: state));
}

class CoopApp extends StatelessWidget {
  const CoopApp({super.key, required this.state});

  final CoopState state;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Coop Agricole',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF2E7D32),
        useMaterial3: true,
      ),
      home: HomeScreen(state: state),
    );
  }
}
