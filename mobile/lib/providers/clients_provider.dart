import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/client.dart';
import '../services/api_service.dart';

class ClientsProvider with ChangeNotifier {
  ClientsProvider() {
    _restaurerFiltres();
  }

  List<Client> _clients = [];
  bool _isLoading = false;
  bool _filtresRestaures = false;
  String _searchQuery = '';
  Set<String> _crmFiltres = {};
  String _crmTri = 'nom';
  String? _lastError;
  int _visibleCount = 40;
  static const int _pageSize = 40;

  List<Client> get clients => _clients;
  bool get isLoading => _isLoading;
  String get searchQuery => _searchQuery;
  /// Filtres cumulables de la liste CRM (statuts, sansContact, meilleurs) et tri choisi.
  Set<String> get crmFiltres => _crmFiltres;
  String get crmTri => _crmTri;
  String? get lastError => _lastError;
  bool get hasMore => _visibleCount < _clients.length;

  List<Client> get clientsPage => _clients.length > _visibleCount ? _clients.sublist(0, _visibleCount) : _clients;

  void chargerPlus() {
    _visibleCount = (_visibleCount + _pageSize).clamp(0, _clients.length + _pageSize);
    notifyListeners();
  }

  Future<void> ensureFiltresRestaures() async {
    if (_filtresRestaures) return;
    await _restaurerFiltres();
  }

  Future<void> chargerClients({String? statut}) async {
    await ensureFiltresRestaures();
    _isLoading = true;
    _visibleCount = _pageSize;
    notifyListeners();
    try {
      final data = await ApiService.getClients(statut: statut);
      _clients = data.map((json) => Client.fromJson(json)).toList();
    } catch (e) {
      debugPrint('Erreur: $e');
    }
    _isLoading = false;
    notifyListeners();
  }

  Future<void> rechercherClients(String query, {bool sauvegarder = true}) async {
    await ensureFiltresRestaures();
    if (sauvegarder) {
      await setSearchQuery(query);
    }
    _isLoading = true;
    notifyListeners();
    try {
      final data = await ApiService.rechercherClients(query);
      _clients = data.map((json) => Client.fromJson(json)).toList();
    } catch (e) {
      debugPrint('Erreur: $e');
    }
    _isLoading = false;
    notifyListeners();
  }

  Future<void> setSearchQuery(String query) async {
    _searchQuery = query;
    await _sauvegarderFiltres();
  }

  Future<void> appliquerRecherchePersistante() async {
    await ensureFiltresRestaures();
    final query = _searchQuery.trim();
    if (query.length >= 2) {
      await rechercherClients(query, sauvegarder: false);
      return;
    }
    await chargerClients();
  }

  Future<void> viderRecherche() async {
    await setSearchQuery('');
    await chargerClients();
  }

  Future<void> chargerClientsPourCrm() async {
    await ensureFiltresRestaures();
    final query = _searchQuery.trim();
    if (query.length >= 2) {
      await rechercherClients(query, sauvegarder: false);
      return;
    }
    // Tous les clients : les filtres (cumulables) et le tri sont appliqués dans l'application.
    await chargerClients();
  }

  Future<void> definirFiltresCrm(Set<String> filtres) async {
    _crmFiltres = {...filtres};
    notifyListeners();
    await _sauvegarderFiltres();
  }

  Future<void> definirTriCrm(String tri) async {
    _crmTri = tri;
    notifyListeners();
    await _sauvegarderFiltres();
  }

  Future<void> rechercherClientsCrm(String query) async {
    await setSearchQuery(query);
    await chargerClientsPourCrm();
  }

  Future<void> viderRechercheCrm() async {
    await setSearchQuery('');
    await chargerClientsPourCrm();
  }

  Future<bool> ajouterClient(Map<String, dynamic> data) async {
    try {
      _lastError = null;
      await ApiService.creerClient(data);
      await chargerClients();
      return true;
    } catch (e) {
      _lastError = e.toString().replaceFirst('Exception: ', '');
      debugPrint('Erreur: $e');
      notifyListeners();
      return false;
    }
  }

  Future<String?> ajouterClientEtRetourId(Map<String, dynamic> data) async {
    try {
      _lastError = null;
      final created = await ApiService.creerClient(data);
      await chargerClients();
      return created['_id']?.toString();
    } catch (e) {
      _lastError = e.toString().replaceFirst('Exception: ', '');
      debugPrint('Erreur: $e');
      notifyListeners();
      return null;
    }
  }

  Future<bool> mettreAJourClient(String id, Map<String, dynamic> data) async {
    try {
      _lastError = null;
      await ApiService.mettreAJourClient(id, data);
      await chargerClients();
      return true;
    } catch (e) {
      _lastError = e.toString().replaceFirst('Exception: ', '');
      debugPrint('Erreur: $e');
      notifyListeners();
      return false;
    }
  }

  Future<bool> supprimerClient(String id) async {
    try {
      _lastError = null;
      await ApiService.supprimerClient(id);
      await appliquerRecherchePersistante();
      return true;
    } catch (e) {
      _lastError = e.toString().replaceFirst('Exception: ', '');
      debugPrint('Erreur: $e');
      notifyListeners();
      return false;
    }
  }

  Future<void> _restaurerFiltres() async {
    final prefs = await SharedPreferences.getInstance();
    _searchQuery = prefs.getString('clients.searchQuery') ?? '';
    final filtres = prefs.getStringList('crm.clients.filtres');
    // Ancien réglage : un seul statut.
    final ancienStatut = prefs.getString('crm.clients.statut') ?? '';
    _crmFiltres = filtres != null ? filtres.toSet() : {if (ancienStatut.isNotEmpty) ancienStatut};
    _crmTri = prefs.getString('crm.clients.tri') ?? 'nom';
    _filtresRestaures = true;
    notifyListeners();
  }

  Future<void> _sauvegarderFiltres() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('clients.searchQuery', _searchQuery);
    await prefs.setStringList('crm.clients.filtres', _crmFiltres.toList());
    await prefs.setString('crm.clients.tri', _crmTri);
  }
}
