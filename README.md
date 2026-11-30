# Fülltyp-Suche

Suchfeld statt Pfeilreihe an Silos, Lade- und Kaufstationen, dazu die
Abgabemenge in Litern.

Silos, Verkaufs- und Kaufstationen reihen alle Fülltypen nebeneinander auf. Auf einer Karte mit vielen Früchten klickt man sich mit den kleinen Pfeilen endlos durch diese Reihe, und alphabetisch sortiert ist sie meist auch nicht.

Diese Mod ersetzt die Reihe durch ein Fenster mit Suchfeld. Wie gewohnt hinfahren und das Befüllen starten: ein "k" eingetippt, schon stehen nur noch die Fülltypen mit K da, nach dem "a" bleibt Kalk übrig. Enter lädt den obersten Eintrag, ein Klick auf eine Zeile lädt diese. Ein leeres Feld zeigt alles, nach Namen sortiert.

Umlaute sind egal: Man kann sie ausschreiben oder einfach die Punkte weglassen, "Dünger" wird so oder so gefunden. Mehrere Wörter gehen auch, in beliebiger Reihenfolge. Der letzte Begriff bleibt im Feld stehen, die nächste Fuhre Dünger ist also zwei Tastendrücke entfernt.

Ist der Fülltyp gewählt, fragt die Station nach der Menge in Litern. Eine Zahl eingetippt, und das Silo hört bei dieser Menge auf; ein leeres Feld lädt wie immer alles. Über dem Feld steht, was höchstens geht - je nachdem, was kleiner ist, der Vorrat im Silo oder der freie Platz im Hänger. Die zuletzt eingegebene Menge steht schon im Feld. Helfer werden nie begrenzt, und wer gar nicht gefragt werden will, schaltet die Abfrage in der `config.xml` ab.

Nicht jede Station fragt auf dieselbe Weise. Palettenshops auf der Karte, Kaufstationen aus anderen Mods, was irgendwo verbaut ist - sie alle bringen ihr eigenes Fenster mit eigener Reihe mit. Die Mod erkennt so eine Reihe an den Namen darin, und zwar unabhängig davon, welche Karte oder welcher Mod sie hingestellt hat: Das Suchfeld legt sich über dieses Fenster, und nach der Wahl stellt man darin wie gewohnt Anzahl und alles Weitere ein.

Das Fenster erscheint standardmäßig ab fünf Fülltypen, darunter reicht die Auswahl des Spiels. Diese Grenze steht in `modSettings/FS25_FillTypeSearch/config.xml`.

Passt einmal etwas nicht, bleibt es beim Fenster des Spiels - blockiert wird keine Station. Gesucht wird nur am eigenen Bildschirm, im Mehrspieler wird dabei nichts gesendet.

Skript-Mod, läuft daher nur auf PC und Mac.

## Installation

Die ZIP aus den [Releases](../../releases) herunterladen und in den
Mods-Ordner legen:

    Dokumente\My Games\FarmingSimulator2025\mods

Auf einem Dedicated Server gehoert sie in dessen Mods-Ordner.

## Beim Update

Wer die eigenstaendige Mod "Silo-Abgabemenge" (FS25_SiloUnloadAmount)
liegen hat: **die muss raus**. Sie steckt seit 1.4.0.0 hier mit drin,
nebeneinander wuerde zweimal nach der Menge gefragt.

Die neue ZIP einfach ueber die alte legen, der Dateiname bleibt gleich.
Ein neuer Spielstand ist nicht noetig, die Mod schreibt nichts hinein. Die
Einstellung in modSettings\FS25_FillTypeSearch\config.xml bleibt stehen,
und Tasten belegt die Mod keine. Im Mehrspieler gehoert die neue Fassung
auf den Server; wer sie zusaetzlich im eigenen Mods-Ordner liegen hat,
tauscht sie dort mit aus, sonst passen Server und Spieler nicht zusammen.
Zu beachten ist nur die Spielversion, siehe unten.

## Stand

Version 1.4.0.0, gebaut gegen descVersion 116 - damit wird Patch 1.25.1
oder neuer vorausgesetzt.

## Discord

Fragen, Fehler und Ideen zur Mod am besten auf unserem Discord-Server
"Furchenpfuscher": https://discord.gg/vsAhgaf43w

## Lizenz

Alle Rechte vorbehalten, Einzelheiten in LICENSE.txt. Der Quelltext liegt
offen, damit man sieht, was die Mod tut - eine Freigabe zur
Weiterverwendung ist das nicht.
