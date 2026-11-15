const test = require('node:test');
const assert = require('node:assert/strict');
const l = require('../services/livraisons_a_faire');

const now = new Date(2026, 10, 15, 21, 0);
const titres = (alertes) => alertes.map((a) => a.titre);

test('date prévue : livraison planifiée la plus proche, sinon date de la commande', () => {
  assert.equal(l.dateLivraisonPrevue({ date_livraison: '2026-12-20' }).getMonth(), 11);
  const c = {
    date_livraison: '2026-12-20',
    livraisons: [
      { statutLivraison: 'planifiee', dateLivraisonPrevue: '2026-12-05' },
      { statutLivraison: 'livree', dateLivraisonPrevue: '2026-11-01' },
    ],
  };
  assert.equal(l.dateLivraisonPrevue(c).getDate(), 5);
  assert.equal(l.dateLivraisonPrevue({}), null);
});

test('une commande à livrer en décembre ne crée pas de tâche pour aujourd’hui', () => {
  const alertes = l.alertesCommandes([{ statut: 'payee', date_livraison: '2026-12-20' }], now);
  assert.deepEqual(titres(alertes), ['Commandes à livrer']);
  const a = alertes[0];
  assert.equal(new Date(a.dateEcheance).getMonth(), 11, 'tâche datée du jour de livraison');
  assert.match(a.message, /prochaine le 20 décembre/);
});

test('commandes payées sans livraison à venir : ventes terminées, pas de tâche', () => {
  const historique = [
    { statut: 'payee' },
    { statut: 'payee', date_livraison: '2026-11-14' },
    { statut: 'payee', livraisons: [{ statutLivraison: 'livree', dateLivraisonPrevue: '2026-11-01' }] },
    { statut: 'en_attente' },
  ];
  assert.deepEqual(l.alertesCommandes(historique, now), []);
});

test('commandes sans date ou dues : tâche aujourd’hui, avec le nombre prévu plus tard', () => {
  const alertes = l.alertesCommandes([
    { statut: 'confirmee' },
    { statut: 'payee', livraisons: [{ statutLivraison: 'planifiee', dateLivraisonPrevue: '2026-11-14' }] },
    { statut: 'payee', date_livraison: '2026-12-20' },
    { statut: 'payee' },
  ], now);
  const livrer = alertes.find((a) => a.titre === 'Commandes à livrer');
  assert.equal(new Date(livrer.dateEcheance).getDate(), 15);
  assert.equal(livrer.message, '2 commandes à livrer (+ 1 plus tard)');
});

test('préparation : 2 jours avant la livraison', () => {
  const proche = l.alertesCommandes([{ statut: 'confirmee', date_livraison: '2026-11-17' }], now);
  const prep = proche.find((a) => a.titre === 'Commandes à préparer');
  assert.equal(new Date(prep.dateEcheance).getDate(), 15, 'livraison dans 2 jours : à préparer aujourd’hui');

  const loin = l.alertesCommandes([{ statut: 'confirmee', date_livraison: '2026-12-20' }], now);
  const prepLoin = loin.find((a) => a.titre === 'Commandes à préparer');
  assert.equal(new Date(prepLoin.dateEcheance).getDate(), 18);
  assert.equal(new Date(prepLoin.dateEcheance).getMonth(), 11);
});

test('aucune commande en cours : aucune tâche', () => {
  assert.deepEqual(l.alertesCommandes([{ statut: 'livree' }, { statut: 'annulee' }], now), []);
});
