import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/client.dart';
import '../../providers/auth_provider.dart';
import '../../providers/clients_provider.dart';
import '../../utils/contact_launcher.dart';
import '../../utils/crm_labels.dart';
import '../../utils/money_format.dart';
import '../../widgets/crm/crm_widgets.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/filter_styles.dart';
import 'client_detail_screen.dart';
import 'client_form_dialog.dart';
import 'crm_common.dart';

/// Filtres cumulables de la liste des clients (menu déroulant à choix multiples).
const clientsFiltresStatut = {'prospect': 'Prospects', 'actif': 'Actifs', 'inactif': 'Inactifs'};
const clientsFiltresAutres = {'sansContact': 'Sans contact 30 j', 'meilleurs': 'Meilleurs clients'};

/// Ordres de tri de la liste des clients.
const clientsTris = {
  'nom': 'Nom (A → Z)',
  'nom_desc': 'Nom (Z → A)',
  'recent': 'Plus récents d’abord',
  'ancien': 'Plus anciens d’abord',
};

String _cleTri(Client c) {
  const accents = {'à': 'a', 'â': 'a', 'ä': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'î': 'i', 'ï': 'i', 'ô': 'o', 'ö': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ç': 'c'};
  final brut = '${c.nom} ${c.prenom}'.trim().toLowerCase();
  return brut.split('').map((ch) => accents[ch] ?? ch).join();
}

/// Filtre puis trie les clients. Statuts cumulés (l'un ou l'autre) ; « Sans contact 30 j » et
/// « Meilleurs clients » (20 plus gros CA) s'ajoutent comme conditions supplémentaires.
List<Client> filtrerEtTrierClients(
  List<Client> clients, {
  Set<String> filtres = const {},
  String tri = 'nom',
  DateTime? now,
}) {
  final today = now ?? DateTime.now();
  final statuts = filtres.where(clientsFiltresStatut.containsKey).toSet();
  var out = clients.where((c) => statuts.isEmpty || statuts.contains(c.statut)).toList();
  if (filtres.contains('sansContact')) {
    out = out
        .where((c) => c.statut != 'inactif')
        .where((c) => c.dernierContactLe == null || today.difference(c.dernierContactLe!).inDays >= 30)
        .toList();
  }
  if (filtres.contains('meilleurs')) {
    out = (out.where((c) => c.chiffreAffairesCumul > 0).toList()
          ..sort((a, b) => b.chiffreAffairesCumul.compareTo(a.chiffreAffairesCumul)))
        .take(20)
        .toList();
  }
  int parNom(Client a, Client b) => _cleTri(a).compareTo(_cleTri(b));
  int parDate(Client a, Client b) {
    // Clients sans date de création en dernier.
    if (a.createdAt == null || b.createdAt == null) return a.createdAt == null ? (b.createdAt == null ? 0 : 1) : -1;
    return a.createdAt!.compareTo(b.createdAt!);
  }

  switch (tri) {
    case 'nom_desc':
      out.sort((a, b) => parNom(b, a));
    case 'recent':
      out.sort((a, b) => a.createdAt == null || b.createdAt == null ? parDate(a, b) : parDate(b, a));
    case 'ancien':
      out.sort(parDate);
    default:
      out.sort(parNom);
  }
  return out;
}

class ClientsTab extends StatefulWidget {
  const ClientsTab({super.key});

  @override
  State<ClientsTab> createState() => _ClientsTabState();
}

class _ClientsTabState extends State<ClientsTab> {
  final TextEditingController _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  Future<void> _init() async {
    final provider = context.read<ClientsProvider>();
    await provider.ensureFiltresRestaures();
    if (!mounted) return;
    _search.text = provider.searchQuery;
    await provider.chargerClientsPourCrm();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _basculerFiltre(String cle, bool actif) {
    final provider = context.read<ClientsProvider>();
    final filtres = {...provider.crmFiltres};
    actif ? filtres.add(cle) : filtres.remove(cle);
    provider.definirFiltresCrm(filtres);
  }

  /// Menu déroulant à choix multiples : statuts cumulables puis vues calculées.
  Widget _menuFiltres(ClientsProvider provider, List<Client> base, bool large) {
    final filtres = provider.crmFiltres;
    int nb(String cle) => filtrerEtTrierClients(base, filtres: {cle}).length;
    CheckboxMenuButton coche(String cle, String libelle) => CheckboxMenuButton(
          key: ValueKey('filtre-client-$cle'),
          closeOnActivate: false,
          value: filtres.contains(cle),
          onChanged: (v) => _basculerFiltre(cle, v == true),
          child: Text('$libelle (${nb(cle)})'),
        );
    return MenuAnchor(
      alignmentOffset: const Offset(0, 4),
      menuChildren: [
        const _MenuTitre('Statut'),
        for (final e in clientsFiltresStatut.entries) coche(e.key, e.value),
        const Divider(height: 8),
        const _MenuTitre('Suivi'),
        for (final e in clientsFiltresAutres.entries) coche(e.key, e.value),
        if (filtres.isNotEmpty) ...[
          const Divider(height: 8),
          MenuItemButton(
            leadingIcon: const Icon(Icons.filter_alt_off_outlined, size: 18),
            onPressed: () => provider.definirFiltresCrm({}),
            child: const Text('Tous les clients'),
          ),
        ],
      ],
      builder: (context, controller, _) {
        void toggle() => controller.isOpen ? controller.close() : controller.open();
        final icon = Badge(
          isLabelVisible: filtres.isNotEmpty,
          label: Text('${filtres.length}'),
          child: const Icon(Icons.filter_list, size: 20),
        );
        if (!large) return IconButton.outlined(tooltip: 'Filtres', visualDensity: VisualDensity.compact, onPressed: toggle, icon: icon);
        return OutlinedButton.icon(
          onPressed: toggle,
          style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 12)),
          icon: icon,
          label: const Text('Filtres'),
        );
      },
    );
  }

  /// Menu déroulant du tri : nom ou date de création du client.
  Widget _menuTri(ClientsProvider provider, bool large) {
    return MenuAnchor(
      alignmentOffset: const Offset(0, 4),
      menuChildren: [
        const _MenuTitre('Trier par'),
        for (final e in clientsTris.entries)
          RadioMenuButton<String>(
            key: ValueKey('tri-client-${e.key}'),
            value: e.key,
            groupValue: provider.crmTri,
            onChanged: (v) => provider.definirTriCrm(v ?? 'nom'),
            child: Text(e.value),
          ),
      ],
      builder: (context, controller, _) {
        void toggle() => controller.isOpen ? controller.close() : controller.open();
        const icon = Icon(Icons.sort, size: 20);
        if (!large) return IconButton.outlined(tooltip: 'Trier', visualDensity: VisualDensity.compact, onPressed: toggle, icon: icon);
        return OutlinedButton.icon(
          onPressed: toggle,
          style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 12)),
          icon: icon,
          label: Text(clientsTris[provider.crmTri] ?? 'Trier'),
        );
      },
    );
  }

  void _openClient(Client c) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ClientDetailScreen(client: c)));
  }

  Future<void> _delete(Client c) async {
    final ok = await confirmAction(
      context,
      title: 'Supprimer le client',
      message: 'Supprimer « ${c.nomComplet} » ?',
      confirmLabel: 'Supprimer',
      destructive: true,
    );
    if (!ok || !mounted || c.id == null) return;
    final deleted = await context.read<ClientsProvider>().supprimerClient(c.id!);
    if (mounted) showCrmSnack(context, deleted ? 'Client supprimé' : 'Suppression impossible');
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ClientsProvider>();
    final auth = context.watch<AuthProvider>();
    final role = (auth.user?['role'] ?? '').toString();
    final canDelete = auth.hasPermission('clients.delete') || role == 'gestionnaire_ferme';
    final base = provider.clients.where((c) => c.statut != 'fournisseur').toList();
    final clients = filtrerEtTrierClients(base, filtres: provider.crmFiltres, tri: provider.crmTri);
    final large = MediaQuery.sizeOf(context).width >= 600;
    final libellesFiltres = [
      for (final e in {...clientsFiltresStatut, ...clientsFiltresAutres}.entries)
        if (provider.crmFiltres.contains(e.key)) e.value,
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  style: kFilterTextStyle,
                  decoration: filterDecoration(
                    'Rechercher un client',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: IconButton(
                      tooltip: 'Effacer la recherche',
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () async {
                        _search.clear();
                        await context.read<ClientsProvider>().viderRechercheCrm();
                      },
                    ),
                  ),
                  onChanged: (v) => context.read<ClientsProvider>().rechercherClientsCrm(v),
                ),
              ),
              const SizedBox(width: 8),
              _menuFiltres(provider, base, large),
              const SizedBox(width: 6),
              _menuTri(provider, large),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: 'Nouveau client',
                onPressed: () => showClientFormDialog(context),
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.person_add_alt_1, size: 18),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  [
                    '${clients.length} client${clients.length > 1 ? 's' : ''}',
                    if (libellesFiltres.isNotEmpty) libellesFiltres.join(', '),
                    if (!large) clientsTris[provider.crmTri] ?? '',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: provider.isLoading
              ? const Center(child: CircularProgressIndicator())
              : clients.isEmpty
                  ? EmptyState(
                      icon: Icons.people_outline,
                      title: 'Aucun client pour ces filtres',
                      subtitle: 'Ajoutez un client ou changez les filtres.',
                      actionLabel: 'Nouveau client',
                      onAction: () => showClientFormDialog(context),
                    )
                  : RefreshIndicator(
                      onRefresh: () => context.read<ClientsProvider>().chargerClientsPourCrm(),
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                        itemCount: clients.length,
                        itemBuilder: (_, i) => _ClientTile(
                          client: clients[i],
                          canDelete: canDelete,
                          onOpen: () => _openClient(clients[i]),
                          onEdit: () => showClientFormDialog(context, client: clients[i]),
                          onDelete: () => _delete(clients[i]),
                        ),
                      ),
                    ),
        ),
      ],
    );
  }
}

class _ClientTile extends StatelessWidget {
  final Client client;
  final bool canDelete;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _ClientTile({
    required this.client,
    required this.canDelete,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final wide = MediaQuery.of(context).size.width >= 700;
    final dernier = client.dernierContactLe;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          child: Row(
            children: [
              ClientAvatar(name: client.nomComplet),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(client.nomComplet,
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        const SizedBox(width: 6),
                        CrmPill(clientStatut(client.statut), dense: true, showIcon: false),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        if (client.entreprise.isNotEmpty) client.entreprise,
                        client.telephone,
                        dernier == null ? 'Jamais contacté' : 'Contact : ${relativeDay(dernier).toLowerCase()}',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(formatCompactFcfa(client.chiffreAffairesCumul), style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text('CA cumulé', style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant)),
                ],
              ),
              if (wide) ...[
                IconButton(
                  tooltip: 'Appeler',
                  icon: const Icon(Icons.call_outlined, color: Colors.green),
                  onPressed: () => openContactUri(context, telUri(client.telephone), unavailable: 'Numéro indisponible'),
                ),
                IconButton(
                  tooltip: 'WhatsApp',
                  icon: const Icon(Icons.chat_outlined, color: Colors.teal),
                  onPressed: () => openContactUri(context, whatsappUri(client.telephone), unavailable: 'Numéro indisponible'),
                ),
              ],
              PopupMenuButton<String>(
                tooltip: 'Plus d’actions',
                onSelected: (v) {
                  switch (v) {
                    case 'open':
                      onOpen();
                    case 'call':
                      openContactUri(context, telUri(client.telephone), unavailable: 'Numéro indisponible');
                    case 'whatsapp':
                      openContactUri(context, whatsappUri(client.telephone), unavailable: 'Numéro indisponible');
                    case 'edit':
                      onEdit();
                    case 'delete':
                      onDelete();
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'open', child: Text('Ouvrir la fiche')),
                  if (!wide) const PopupMenuItem(value: 'call', child: Text('Appeler')),
                  if (!wide) const PopupMenuItem(value: 'whatsapp', child: Text('WhatsApp')),
                  const PopupMenuItem(value: 'edit', child: Text('Modifier')),
                  if (canDelete) const PopupMenuItem(value: 'delete', child: Text('Supprimer')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuTitre extends StatelessWidget {
  final String texte;

  const _MenuTitre(this.texte);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: Text(texte, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary)),
      );
}
