# SDIS Pocket

Outil personnel de consultation documentaire et de révision pour sapeurs-pompiers.
Toutes les données restent sur l'appareil.

- `web/` : **application web installable (PWA)** — version utilisée. React, TypeScript, Tailwind, IndexedDB (Dexie), PDF.js, Tesseract (OCR local).
  Publiée automatiquement sur GitHub Pages à chaque modification.
- `SDISPocket/`, `SDISPocket.xcodeproj` : version iOS native (Swift/SwiftUI), conservée pour une éventuelle évolution.

## Développement web

```bash
cd web
npm install
npm run dev     # serveur local
npm run build   # build de production (dist/)
```

L'application ne fournit aucun contenu opérationnel : seuls les documents officiels du SDIS font foi.
