# Editor "Giornate"

## Installazione
1. Fai un commit del progetto, così puoi tornare indietro.
2. Chiudi Godot ed estrai lo zip nella cartella del progetto (quella con `project.godot`).
   Sovrascrive alcuni script: se li hai modificati dopo avermi mandato il progetto,
   controlla le differenze con git.
3. Riapri Godot: Progetto > Impostazioni progetto > Plugin > attiva **Giornate**.
4. In alto, accanto a 2D / 3D / Script, compare la scheda **Giornate**.

## Uso
**Vista giornata**
- "Nuova giornata", poi imposta tempo, energia e scorte nel nodo Giornata.
- "+ Paziente" aggiunge in fondo alla coda. Il filo decide l'ordine di arrivo.
- Un paziente scollegato resta sul grafo ma non compare nel gioco.
- "×" toglie il paziente dalla giornata; il suo file resta ("+ Paziente esistente").
- "Apri" entra nel paziente.

**Vista paziente**
- "+ Esame", "+ Domanda", "+ Voce cartella", "+ Esito", "+ Esito predefinito".
- **Esito**: il campo "Si applica a" decide quando compare. "Un farmaco preciso" (con la sua
  dose) vince su tutto; le altre voci sono categorie calcolate dalle regole mediche (qualsiasi
  cura corretta, cura corretta con dose sbagliata, farmaco non adatto, reazione avversa, nessuna
  cura). Con una categoria scrivi solo il testo del paziente: stato e reputazione li puoi
  lasciare come nelle regole generiche o cambiarli. Un solo esito per categoria.
- **Esito predefinito**: serve solo ai pazienti SENZA malattia (narrativi). Con una malattia
  viene ignorato, e l'editor non permette di crearlo.
- Contano solo i nodi collegati al paziente. L'ordine è quello verticale.
- Voce di cartella -> "recupera una voce" di un'azione: quella domanda la scopre.
- Pazienti con malattia: togliendo "scritte in cartella" compare il nodo "Voce automatica".
  Senza fili la domanda è generata dal gioco; se colleghi una o più tue azioni, la
  sostituiscono (testo, costo e condizioni sono i tuoi). Se metti condizioni a tutte,
  l'informazione può diventare impossibile da scoprire.

**Fatti e flag**
- Stanno in `data/content/story_flags.cfg` (nome="descrizione").
- Nei nodi si scelgono da un menu; "+ Nuovo..." li registra.
- "Importa fatti e flag" registra quelli già usati nei pazienti.
- Rinominare un nome nel cfg NON lo rinomina nei pazienti: il pannello Controlli segnala
  quelli rimasti non registrati.
- Canc elimina i nodi selezionati, Ctrl+D li duplica. L'eliminazione non si annulla.

Si salva con "Salva" o Ctrl+S, e automaticamente quando cambi giornata.
Non c'è Annulla (Ctrl+Z): usa git per recuperare.

Dopo aver cambiato `medical_catalog.cfg` o i nomi, esci dalla scheda e rientra.

## Nel gioco
Nella scena, seleziona il nodo ClinicRoom e trascina la giornata
(`data/content/days/...tres`) nel campo **Day**. Ha la precedenza sui dati di prova.

## File
- `data/content/days/`      una giornata per file
- `data/content/patients/`  un paziente per file
- `data/content/default_rules.tres`  esiti generici

## Prima prova consigliata
1. Crea una giornata con scorte di Mucorin = 8.
2. Un paziente con malattia Bronchite, sintomo detto Febbre, allergene A02,
   "Allergie scritte in cartella" disattivato.
3. Un esame che riveli gli altri sintomi.
4. Salva, riapri Godot, controlla che tutto sia rimasto, poi assegna Day e gioca.
