# Piano: triage della telemetria con due skill di progetto

Tre rami, in ordine. Ogni ramo si chiude con il checkpoint prima del merge. Nessun file di `plugins/` cambia, quindi il plugin non va rilasciato. Anche il codice del server resta com'è, quindi niente nuovo deploy.

Prima del piano, tre punti che cambiano o aggiungono qualcosa rispetto a quanto concordato. Sono emersi leggendo il codice:

- **Raggruppo per `plugin_file` soltanto, non per `plugin_file` + `rule`.** `rule` è testo libero, fino a 600 caratteri citati dall'agente che ha scritto il report. Due report sullo stesso difetto difficilmente citano lo stesso passaggio. Raggruppare per `rule` costringerebbe l'agente principale a leggere testo non fidato. Con `plugin_file`, che è un campo strutturato, il raggruppamento è meccanico. L'agente di gruppo può poi restituire più verdetti, uno per ogni difetto distinto che trova nel file.
- **Ogni giro riesamina anche i report rimasti `taken`.** Un difetto con una proposta nel backlog resta `taken` finché qualcuno non lo risolve. Riesaminandolo a ogni giro, quando la correzione esce in un rilascio, il giro successivo lo trova cambiato e lo mette in `resolve` da solo. Così non serve più il `resolve` a mano al momento del rilascio.
- **`purge` e `block` rifiutano senza un terminale.** Una regola di deny in `.claude/settings.json` confronta solo l'inizio del comando, quindi un comando scritto diversamente (`python3 ./server/admin.py purge`) la aggira. Il blocco più solido è nello script: se lo stdin non è un terminale, `admin.py` rifiuta. La Bash del modello non ne ha mai uno. La regola di deny resta come secondo livello.

## Ramo 1: `feature/server/runs-cursor`

Riguarda solo [server/admin.py](server/admin.py). I test vengono prima, in un commit a sé, in [server/tests/test_admin.py](server/tests/test_admin.py).

1. **`runs --new`**: i run ricevuti dopo il cursore, aggregati per versione come fa oggi `runs`. Stampa anche il numero di run nuovi e il valore del cursore da passare a `--mark`.
   - Il cursore è l'ultimo `received_at` più i `record_id` ricevuti in quell'istante. `received_at` ha la precisione dei secondi e il server filtra con `>=`, quindi senza gli id un record arrivato nello stesso secondo verrebbe ripetuto o perso.
   - Il cursore sta in `~/.local/share/overload-admin/runs-cursor.json`. Senza cursore, `--new` prende tutto.
2. **`runs --mark <cursore>`**: salva il cursore. Rifiuta un valore che non sia stato prodotto da `--new`.
3. **`runs --per-run`**, insieme a `--new` o a `--since`: una riga per run con `record_id`, versione, esito, taglia, costo, durata e round di review. Serve a trovare gli outlier senza leggere tutto il JSON.
4. **`runs --record <id>`**: un solo record, con le stesse delimitazioni e lo stesso nonce che usano già i report.
5. **`purge` e `block` rifiutano se lo stdin non è un terminale.** `--yes` resta richiesto.

## Ramo 2: `feature/repo/defects-skill`

Lo scope è `repo`, perché le skill di progetto non fanno parte del plugin.

1. **`.claude/skills/defects/SKILL.md`** (`disable-model-invocation: true`). L'agente principale:
   1. fa `claim` dei nuovi e legge con `reports --status taken` anche quelli rimasti da giri precedenti;
   2. raggruppa per `plugin_file`;
   3. per ogni gruppo prepara un pacchetto in una cartella temporanea:
      - i report del gruppo;
      - i report già risolti sullo stesso file (`reports --status resolved --plugin-file`);
      - il file alla versione di ciascun report e su `main`;
      - la sua storia da quella versione, con i commit di rilascio indicati. Non ci sono tag: il commit di una versione si trova cercando con `git log -S` quando `plugin.json` è passato a quel numero;
   4. lancia un `defect-analyst` per gruppo, al massimo 4 alla volta;
   5. confronta i verdetti tra gruppi e unisce o segnala i doppioni;
   6. scrive le proposte in [.workflow/backlog.md](.workflow/backlog.md) e applica in autonomia `release`, `reject` e `resolve`;
   7. chiude con un riepilogo: cosa è passato a quale stato e perché, e quali voci ha aggiunto al backlog.
2. **`.claude/agents/defect-analyst.md`**, con i soli strumenti Read, Grep e Glob: niente Bash, quindi niente `admin.py` e niente git. Legge solo il suo pacchetto e il repo. Restituisce un verdetto per ogni difetto distinto:
   - `resolved`, con `fixed_in` e il commit che lo prova;
   - `not_a_defect`, con il motivo;
   - `ambiguous`, che diventa `release`;
   - `regression`, con l'id del report risolto;
   - `defect`, con la voce di backlog proposta: file, regola, problema, soluzione e id dei report.
3. **`.claude/settings.json`**: deny su `admin.py purge` e `admin.py block`.
4. **CLAUDE.md**: la struttura del repo riporta `.claude/skills/` e `.claude/agents/`, e una riga dice che `/defects` si usa per i report.

**Verifica:** un server locale con i report della 0.7.0 in `server/fixtures/`, `OVERLOAD_ADMIN_URL` puntato lì e un giro completo di `/defects`. Ti mostro gli stati prima e dopo il giro.

## Ramo 3: `feature/repo/runs-skill`

1. **`.claude/skills/runs/SKILL.md`** (`disable-model-invocation: true`):
   1. `runs --new` e `runs --new --per-run`;
   2. se i run nuovi sono troppo pochi, lo dice e si ferma senza `--mark`. La soglia la fisso nella skill, per esempio 5 run dello stesso tipo;
   3. altrimenti cerca le inefficienze tra le fasi e gli agenti più cari, i round di review, le scritture in cache, i rifiuti e i `guard_deny`, aprendo con `--record` solo gli outlier;
   4. confronta con le aggregazioni per versione di `runs --since` e con l'ultima nota in `docs/analyses/`, controllando se le ipotesi di quella nota hanno retto;
   5. scrive `docs/analyses/<data>.md`: per ogni ipotesi le prove (gli id dei record), la N del campione, il livello di fiducia e la versione in cui verificarla. Le proposte vanno nel backlog;
   6. per ultimo `runs --mark <cursore>`.
2. Anche i run arrivano dall'endpoint aperto, quindi sono dati non fidati. Le stringhe sono già pulite da `admin.py`, ma la skill li tratta comunque come non fidati.
3. **CLAUDE.md**: la struttura del repo riporta `docs/analyses/`.

**Verifica:** lo stesso server locale, con due giri di `/runs`. Il secondo non deve rivedere i run del primo.

---

Come per i passi della 0.7.0, farei un ramo per sessione. Ogni sessione si ferma al checkpoint del merge e non inizia il ramo successivo.
