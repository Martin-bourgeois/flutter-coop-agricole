import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/collection.dart';
import '../models/producer.dart';

/// Persistance locale : l'application fonctionne sans réseau, les données restent sur le téléphone.
abstract class LocalStore {
  Future<List<Producer>> loadProducers();
  Future<List<Collection>> loadCollections();
  Future<void> saveProducers(List<Producer> producers);
  Future<void> saveCollections(List<Collection> collections);
}

class SharedPrefsStore implements LocalStore {
  static const _producersKey = 'producers';
  static const _collectionsKey = 'collections';

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  @override
  Future<List<Producer>> loadProducers() async {
    final raw = (await _prefs).getString(_producersKey);
    if (raw == null) return [];
    return (jsonDecode(raw) as List).map((e) => Producer.fromJson(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<List<Collection>> loadCollections() async {
    final raw = (await _prefs).getString(_collectionsKey);
    if (raw == null) return [];
    return (jsonDecode(raw) as List).map((e) => Collection.fromJson(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<void> saveProducers(List<Producer> producers) async {
    await (await _prefs).setString(_producersKey, jsonEncode(producers.map((p) => p.toJson()).toList()));
  }

  @override
  Future<void> saveCollections(List<Collection> collections) async {
    await (await _prefs).setString(_collectionsKey, jsonEncode(collections.map((c) => c.toJson()).toList()));
  }
}

/// Implémentation en mémoire, utilisée par les tests.
class MemoryStore implements LocalStore {
  List<Producer> producers = [];
  List<Collection> collections = [];

  @override
  Future<List<Producer>> loadProducers() async => [...producers];
  @override
  Future<List<Collection>> loadCollections() async => [...collections];
  @override
  Future<void> saveProducers(List<Producer> value) async => producers = [...value];
  @override
  Future<void> saveCollections(List<Collection> value) async => collections = [...value];
}
