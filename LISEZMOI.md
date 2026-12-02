# Mermoz Gbairai News

Le réseau anonyme et fun des élèves de Mermoz. Chaque gbairai vit 24 h.

## Ce qu'il y a dedans

| Fichier | Rôle |
|---|---|
| `index.html` | Le site complet (accueil, Top 10, fil, publication, règles, modération) |
| `config.js` | Les 2 valeurs de votre base Supabase |
| `supabase.sql` | La base de données à créer en un copier-coller |
| `manifest.webmanifest`, `sw.js`, icônes | Installation sur téléphone comme une appli |
| `cover.png` | Image d'aperçu quand on partage le lien |
| `vercel.json` | Réglage de cache pour Vercel |
| `notifications.sql`, `api/notify.js`, `package.json` | Les notifications sur le téléphone |

Sans base de données, le site marche en **mode démo** : chaque téléphone ne voit que ses propres gbairais.
Pour que tout le campus partage le même fil, suivez les 3 étapes ci-dessous (gratuit).

## 1. Créer la base de données (Supabase, 5 minutes)

1. Créez un compte sur **supabase.com**, puis **New project** (nom : `mermoz-gbairai`, région : Europe).
2. Ouvrez **SQL Editor → New query**, collez tout le contenu de `supabase.sql`, cliquez **Run**.
3. Ouvrez **Project Settings → API** et copiez :
   - **Project URL** → dans `config.js`, à `supabaseUrl`
   - **anon public** key → dans `config.js`, à `supabaseAnonKey`

Ne mettez **jamais** la clé `service_role` dans `config.js`.

## 2. Vous déclarer comme administrateur (une seule fois)

Vous êtes **le seul administrateur** : la base de données refuse un deuxième compte.

1. Supabase → **Authentication → Users → Add user** : **votre** e-mail + un mot de passe solide, cochez « Auto Confirm User ».
2. **SQL Editor**, exécutez (avec votre e-mail) :
   ```sql
   insert into public.moderators (user_id)
     select id from auth.users where email = 'votre-email@exemple.com';
   ```
3. Votre espace administrateur est à l'adresse secrète **`…/#admin`** (il n'y a plus de lien public vers lui).
   Gardez cette adresse et votre mot de passe pour vous.

Pour changer d'administrateur plus tard : `delete from public.moderators;` puis refaites l'étape 2.

## 3. Mettre en ligne (Vercel, comme le site BEM)

1. Mettez tous les fichiers dans un dépôt GitHub (ex. `mermoz-gbairai-news`).
2. Sur **vercel.com → Add New → Project**, importez ce dépôt, aucun réglage de build, **Deploy**.
3. Dans Vercel → **Settings → Domains**, vous pouvez choisir `mermoz-gbairai-news.vercel.app`.

## 4. Activer les notifications (10 minutes)

Les élèves touchent **🔔** en haut du site : leur téléphone est prévenu des nouveaux gbairais (au plus 1 notification toutes les 5 min, sans le texte du gbairai) et de chaque annonce de l'administration.

1. **Supabase → SQL Editor** : collez tout `notifications.sql`, **Run**.
2. **Vercel → Settings → Environment Variables**, ajoutez :
   - `SUPABASE_URL` : la même adresse que dans `config.js`
   - `SUPABASE_SERVICE_KEY` : Supabase → Project Settings → API → clé **service_role** (secrète)
   - `VAPID_PUBLIC_KEY` : la valeur `vapidPublicKey` de `config.js`
   - `VAPID_PRIVATE_KEY` : la clé privée (secrète)
   - `WEBHOOK_SECRET` : un mot de passe de votre choix
   Puis **Deployments → Redeploy**.
3. **Supabase → Database → Webhooks → Create a new hook** (deux fois : table `gbairais`, puis table `announcements`) :
   - Events : **Insert** seulement · Type : **HTTP Request** · Method : **POST**
   - URL : `https://mermoz-gbairai-news.vercel.app/api/notify`
   - HTTP Headers : ajoutez `x-webhook-secret` = votre `WEBHOOK_SECRET`

Sur **iPhone**, les notifications ne marchent que si l'élève a ajouté le site à l'écran d'accueil (Partager → « Sur l'écran d'accueil ») et l'ouvre depuis l'icône. Sur Android, ça marche directement dans Chrome.

## Vos pouvoirs d'administrateur

Ouvrez `…/#admin` et connectez-vous. Un badge **Admin** apparaît en haut, et chaque gbairai du fil affiche deux boutons en plus.

- **Supprimer** n'importe quel gbairai (appuyer 2 fois pour confirmer).
- **Bloquer** : bloque le téléphone qui l'a écrit et efface tous ses gbairais. Ce téléphone ne peut plus publier.
- **État de la plateforme** :
  - *Ouverte* : tout fonctionne.
  - *Pause des publications* : les élèves lisent et réagissent, mais ne peuvent plus publier.
  - *Fermée* : plus personne ne voit les gbairais, sauf vous. Pour les abus graves.
  - Un message peut s'afficher aux élèves, par exemple « Pause jusqu'à lundi ».
- **Urgence** : « Tout effacer maintenant » vide le fil d'un coup ; « Débloquer tous les téléphones » lève tous les blocages.
- **Signalements** : les élèves peuvent signaler un gbairai. Rien n'est masqué automatiquement : vous voyez les gbairais signalés dans l'onglet « Signalés » et vous décidez.

Seule exception : chaque élève peut supprimer **son propre** gbairai (grâce à un jeton gardé sur son téléphone). Il ne peut pas toucher aux autres.

En mode démo (sans base de données), essayez l'espace administrateur avec n'importe quel e-mail et le mot de passe `demo`.

Bon à savoir : le blocage vise le navigateur du téléphone. Un élève qui efface les données de son navigateur peut revenir ; bloquez-le à nouveau ou mettez la plateforme en pause.

## Sécurité déjà en place

- Le public ne voit que les gbairais visibles de moins de 24 h.
- Personne ne peut modifier ou supprimer un gbairai, sauf l'administrateur et l'auteur pour le sien.
- L'auteur peut supprimer le sien grâce à un jeton gardé sur son téléphone (jamais son identité).
- Seul l'administrateur peut supprimer, masquer, bloquer ou fermer la plateforme ; un 2e administrateur est refusé.
- 5 gbairais maximum par appareil toutes les 10 minutes, champ piège anti-robots.
- Numéros de téléphone, liens et @comptes sont refusés à la publication (règle « pas d'infos privées »).

Facultatif : pour effacer vraiment les vieux gbairais de la base, activez l'extension `pg_cron`
et exécutez la commande indiquée à la fin de `supabase.sql`.

## Modifier le nom ou les couleurs

- Nom : cherchez « Mermoz » dans `index.html` et `manifest.webmanifest`.
- Jaune principal : `--blue:#FACC15` en haut de `index.html`.
- Après une mise à jour, changez le numéro `mgn-v2` (par ex. en `mgn-v3`) dans `sw.js`.
