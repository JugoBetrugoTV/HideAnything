# Release-Ablauf (GitHub → Wago)

Hide Anything wird nur noch über **Wago** und **GitHub Releases** verteilt.
Gebaut und hochgeladen wird automatisch von GitHub Actions
(`.github/workflows/release.yml`, BigWigs-Packager).

## Einmalig einrichten

1. **Wago-API-Token holen:** auf addons.wago.io anmelden → Account → API Keys →
   neuen Schlüssel erstellen.
2. **Wago-Projekt-ID nachsehen:** auf der Wago-Seite des Addons (Developer
   Dashboard) steht die Project ID, 8 Zeichen.
3. Im GitHub-Repo unter **Settings → Secrets and variables → Actions**:
   - Reiter *Secrets* → **New repository secret**: Name `WAGO_API_TOKEN`, Wert = der Token.
   - Reiter *Variables* → **New repository variable**: Name `WAGO_PROJECT_ID`, Wert = die Projekt-ID.
4. Unter **Settings → Actions → General → Workflow permissions** muss
   *Read and write permissions* aktiv sein (für die GitHub-Releases).

## Testbuild (lädt nichts hoch)

GitHub → **Actions** → *Release* → **Run workflow**. Das fertige Zip hängt
danach unten am Lauf unter *Artifacts*. So lässt sich vor dem ersten echten
Release prüfen, ob das Paket stimmt.

## Neue Version veröffentlichen

1. `## Version:` in **allen fünf** `.toc`-Dateien auf die neue Nummer setzen.
2. Oben in `CHANGELOG.md` den Abschnitt für die Version schreiben.
3. Committen, dann den Tag setzen und hochschieben:

   ```
   git tag v1.10.1
   git push origin main --tags
   ```

Der Workflow bricht ab, wenn die Tag-Nummer nicht zu einer `.toc` passt oder
Token/Projekt-ID fehlen. Sonst landet das Zip auf Wago und als GitHub Release.

Tags mit `alpha` oder `beta` im Namen (z. B. `v1.11.0-beta1`) werden vom
Packager als Alpha/Beta hochgeladen. Dafür muss `## Version:` in den
`.toc`-Dateien genau so lauten (`1.11.0-beta1`).
