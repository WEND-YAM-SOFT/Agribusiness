// Tâches automatiques « Commandes à préparer / à livrer » : elles suivent la date de livraison des commandes.

function readStatus(row) {
  return (row?.statut || row?.status || '').toString();
}

function toArray(value) {
  return Array.isArray(value) ? value : [];
}

function jour(d) {
  return new Date(d.getFullYear(), d.getMonth(), d.getDate());
}

function dateValide(v) {
  if (!v) return null;
  const d = new Date(v);
  return Number.isNaN(d.getTime()) ? null : d;
}

const LIVRAISON_OUVERTE = ['planifiee', 'en_cours'];

/**
 * Commande encore à livrer : confirmée, en préparation, ou avec une livraison planifiée / en cours.
 * Une commande payée est une vente terminée : elle n'est à livrer que si sa date de livraison est à venir
 * (payée d'avance, livrée à la sortie de la bande par exemple).
 */
function estALivrer(c, now = new Date()) {
  const statut = readStatus(c);
  if (['annulee', 'livree'].includes(statut)) return false;
  if (toArray(c.livraisons || c.deliveries).some((l) => LIVRAISON_OUVERTE.includes(l?.statutLivraison))) return true;
  if (['confirmee', 'en_preparation'].includes(statut)) return true;
  if (statut === 'payee') {
    const d = dateValide(c.date_livraison || c.dateLivraison);
    return !!d && jour(d) >= jour(now);
  }
  return false;
}

/** Date prévue de livraison : la plus proche des livraisons planifiées, sinon la date de la commande ; null si inconnue. */
function dateLivraisonPrevue(c) {
  const planifiees = toArray(c.livraisons || c.deliveries)
    .filter((l) => LIVRAISON_OUVERTE.includes(l?.statutLivraison))
    .map((l) => dateValide(l.dateLivraisonPrevue))
    .filter(Boolean)
    .sort((a, b) => a - b);
  return planifiees[0] || dateValide(c.date_livraison || c.dateLivraison);
}

/**
 * Commandes dues : sans date (à traiter maintenant) ou dont la livraison tombe d'ici `avanceJours` jours.
 * Renvoie aussi la prochaine date future, pour planifier la tâche à ce jour-là.
 */
function repartirParDate(commandes, now, avanceJours = 0) {
  const limite = jour(now);
  limite.setDate(limite.getDate() + avanceJours);
  let dues = 0;
  let prochaine = null;
  let nbPlusTard = 0;
  for (const c of commandes) {
    const d = dateLivraisonPrevue(c);
    if (!d || jour(d) <= limite) {
      dues += 1;
    } else {
      nbPlusTard += 1;
      if (!prochaine || d < prochaine) prochaine = d;
    }
  }
  return { dues, nbPlusTard, prochaine };
}

function pluriel(n, mot) {
  return `${n} ${mot}${n > 1 ? 's' : ''}`;
}

/**
 * Tâches automatiques des commandes. Une commande à livrer plus tard n'apparaît plus aujourd'hui :
 * la tâche est datée de la prochaine livraison (2 jours avant pour la préparation).
 */
function alertesCommandes(commandes, now = new Date()) {
  const out = [];
  const base = { type: 'vente', priorite: 'haute', source: 'commercial', automatique: true };
  const dateCourte = (d) => d.toLocaleDateString('fr-FR', { day: 'numeric', month: 'long' });

  const aPreparer = commandes.filter((c) => ['confirmee', 'en_preparation'].includes(readStatus(c)));
  const prep = repartirParDate(aPreparer, now, 2);
  if (prep.dues > 0 || prep.prochaine) {
    const avant = prep.prochaine ? new Date(prep.prochaine.getTime() - 2 * 86400000) : null;
    out.push({
      ...base,
      id: 'commercial-prepare',
      titre: 'Commandes à préparer',
      message: prep.dues > 0
        ? `${pluriel(prep.dues, 'commande')} à préparer${prep.nbPlusTard ? ` (+ ${prep.nbPlusTard} plus tard)` : ''}`
        : `${pluriel(prep.nbPlusTard, 'commande')} à préparer pour le ${dateCourte(prep.prochaine)}`,
      dateEcheance: (prep.dues > 0 ? now : avant).toISOString(),
    });
  }

  const aLivrer = commandes.filter((c) => estALivrer(c, now));
  const liv = repartirParDate(aLivrer, now, 0);
  if (liv.dues > 0 || liv.prochaine) {
    out.push({
      ...base,
      id: 'commercial-livraison',
      titre: 'Commandes à livrer',
      message: liv.dues > 0
        ? `${pluriel(liv.dues, 'commande')} à livrer${liv.nbPlusTard ? ` (+ ${liv.nbPlusTard} plus tard)` : ''}`
        : `${pluriel(liv.nbPlusTard, 'commande')} à livrer, prochaine le ${dateCourte(liv.prochaine)}`,
      dateEcheance: (liv.dues > 0 ? now : liv.prochaine).toISOString(),
    });
  }
  return out;
}

module.exports = { estALivrer, dateLivraisonPrevue, repartirParDate, alertesCommandes };
