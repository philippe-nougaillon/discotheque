# Discothèque

> A modern Ruby on Rails 8.1 web application to catalog, search, scan, preview, and export your personal collection of **Vinyl records** and **CDs**.

![Ruby 4.0](https://img.shields.io/badge/Ruby-4.0.10-CC342D?logo=ruby&logoColor=white)
![Rails 8.1](https://img.shields.io/badge/Rails-8.1-D30001?logo=rubyonrails&logoColor=white)
![Tailwind CSS 4](https://img.shields.io/badge/Tailwind_CSS-4-06B6D4?logo=tailwindcss&logoColor=white)
![Hotwire](https://img.shields.io/badge/Hotwire-Turbo_%2B_Stimulus-77E8B9?logoColor=black)
![SQLite](https://img.shields.io/badge/SQLite-3-003B57?logo=sqlite&logoColor=white)

---

## Screenshots

### Collection View & Multi-Format Export

Browse your library in an Apple Music–inspired light/dark interface with a collapsible sidebar, live counters (**Toute la collection**, **Vinyles**, **CD**), instant search and format filtering powered by Turbo Frames, one-click album preview triggers on hover, stylized fallback artwork for records without covers, and one-click export matching your active filters.

![Collection overview with export dropdown](docs/screenshots/collection.png)

### AI Cover Scanner & Add Disc

Capture a cover photo with your device camera or upload an image — **Discothèque** analyzes the sleeve using the Google Gemini API and automatically pre-fills the artist, album title, release year, genre, label, and format.

![Cover scanner with pre-filled disc form](docs/screenshots/cover-scanner.png)

### Disc Detail Page & Album Previews

View full album artwork in a hero layout with format badge, release metadata, personal notes, quick edit/delete actions, and a lazy-loaded YouTube tracklist connected to the persistent bottom mini-player.

![Disc detail page](docs/screenshots/disc-detail.png)

### Printable PDF Covers Gallery (PrawnPDF)

Export your collection as an A4 portrait booklet featuring **6 album covers per page** (2 × 3 grid) with the album title and artist centered underneath, automatic pagination, and crisp vector placeholders for records without covers.

<p align="center">
  <img src="docs/screenshots/pdf-covers-gallery.png" alt="PDF Covers Gallery generated with PrawnPDF" width="540" />
</p>

---

## Features

- **Apple Music–Inspired UI & Dark Mode** — Clean, responsive layout with a fixed desktop sidebar, slide-out mobile drawer, light/dark theme toggle (synced with OS preference and persisted in `localStorage`), and harmonized vector fallback artwork across web and PDF exports.
- **Personal Multi-User Collections** — Built-in Rails 8 authentication (sign up, sign in, password reset) with strict per-user data isolation (`Current.user.discs`).
- **Vinyl & CD Cataloging** — Store title, artist, format (`Vinyle` / `CD`), release year, genre, label, optional YouTube video/playlist link, personal notes, and cover artwork (JPEG, PNG, WebP up to 5 MB via Active Storage).
- **YouTube Album Previews & Persistent Mini-Player** — Listen to tracks from any album card or detail page via a `data-turbo-permanent` bottom mini-player powered by the YouTube IFrame Player API. Playback continues smoothly while navigating across the app, with play/pause, previous/next track queue controls, progress scrubber, volume/mute, Picture-in-Picture video resize, and automatic YouTube Data API v3 tracklist lookup (cached 24h, rate-limited) or manual YouTube video/playlist links.
- **Live Search & Filtering** — Instant debounced search across title, artist, genre, and label combined with format filter chips (`Tous`, `Vinyles`, `CD`) updated seamlessly inside a Turbo Frame.
- **AI Cover Recognition** — Scan a record sleeve from your camera or photo library via `DiscCoverScanner` (Gemini API with automatic model fallback and retry handling) to pre-populate the form.
- **Multi-Format Export** — Export either your full collection or the currently filtered selection:

| Format | Endpoint | Details |
| --- | --- | --- |
| **CSV (`.csv`)** | `GET /discs/export.csv` | UTF-8 with BOM, `;` delimiter (Excel-friendly), formula-injection protection |
| **Excel (`.xlsx`)** | `GET /discs/export.xlsx` | Styled workbook (`caxlsx`) with frozen header row, auto-filter, and wrapped notes |
| **PDF — List (`.pdf`)** | `GET /discs/export.pdf` | A4 landscape summary table generated with **PrawnPDF** + `prawn-table` and full UTF-8 (`DejaVuSans`) |
| **PDF — Covers Gallery (`.pdf`)** | `GET /discs/export.pdf?layout=covers` | A4 portrait gallery generated with **PrawnPDF**, **6 covers per page**, album title & artist below each cover |

---

## Tech Stack

- **Backend:** Ruby `4.0.10`, Rails `8.1.4`, SQLite 3, Active Storage, Solid Cache / Solid Queue / Solid Cable
- **Frontend:** Hotwire (`turbo-rails`, `stimulus-rails`), Importmap, Tailwind CSS 4 (`tailwindcss-rails`)
- **Exports:** `csv`, `caxlsx` (`.xlsx`), `prawn` & `prawn-table` (`.pdf`) with bundled `DejaVuSans` TTF fonts
- **Deployment & Ops:** Puma, Thruster, Docker, Kamal
- **Quality & Security:** Minitest, RuboCop (`rubocop-rails-omakase`), Brakeman, Bundler-Audit

---

## Getting Started

### Prerequisites

- Ruby `4.0.10` (see `.ruby-version`)
- Bundler
- SQLite 3

### Installation

```bash
git clone <repository-url>
cd discotheque
bin/setup
```

`bin/setup` installs dependencies, prepares the SQLite database, and clears temporary files.

### Running Locally

Start the Rails server and Tailwind CSS watcher:

```bash
bin/dev
```

Then open [http://localhost:3000](http://localhost:3000) and create an account to start building your collection.

### Configuration (Optional — AI Cover Scanner & YouTube Playback)

To enable automatic album recognition from cover photos, set a Google Gemini API key via environment variable (or Rails credentials under `gemini.api_key`):

```bash
export GEMINI_API_KEY="your-gemini-api-key"

# Optional overrides
export GEMINI_MODEL="gemini-flash-latest"
export GEMINI_FALLBACK_MODELS="gemini-flash-latest,gemini-flash-lite-latest"
```

To enable automatic YouTube tracklist lookup for album previews, set a YouTube Data API v3 key (or Rails credentials under `youtube.api_key`). Even without an API key, you can paste a YouTube video or playlist URL directly on any disc to play it in the persistent mini-player:

```bash
export YOUTUBE_API_KEY="your-youtube-data-api-v3-key"
```

All other features (manual disc entry, cover uploads, manual YouTube links, search/filtering, and CSV/Excel/PDF exports) work without external API keys.

---

## Testing & Quality Checks

Run the full Minitest suite:

```bash
bin/rails test
```

Run code style and security checks individually, or all together via `bin/ci`:

```bash
bin/rubocop
bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error
bin/bundler-audit
bin/ci
```

---

## Deployment

The project includes a production-ready multi-stage `Dockerfile` and `config/deploy.yml` for [Kamal](https://kamal-deploy.org/):

```bash
# Build and run with Docker
docker build -t discotheque .
docker run -d -p 80:80 \
  -e RAILS_MASTER_KEY=$(cat config/master.key) \
  -e GEMINI_API_KEY="your-gemini-api-key" \
  -e YOUTUBE_API_KEY="your-youtube-data-api-v3-key" \
  --name discotheque \
  discotheque
```

---

## Project Structure

```text
app/
├── controllers/
│   ├── discs_controller.rb            # Collection CRUD, search & format filtering
│   ├── disc_exports_controller.rb     # CSV, XLSX, PDF list & PDF covers gallery downloads
│   ├── disc_previews_controller.rb    # Rate-limited, 24h-cached YouTube preview endpoint (HTML & JSON)
│   └── disc_scans_controller.rb       # Rate-limited AI cover scanning endpoint
├── javascript/controllers/
│   ├── autosubmit_controller.js       # Debounced live search & filter submission
│   ├── cover_scanner_controller.js    # Camera capture, preview & Gemini scan workflow
│   ├── dropdown_controller.js         # Accessible Export dropdown behavior
│   ├── player_trigger_controller.js   # Synchronized play/pause triggers on album cards & tracklists
│   ├── sidebar_controller.js          # Responsive mobile navigation drawer
│   ├── theme_controller.js            # Light/dark theme switcher with OS & localStorage sync
│   └── youtube_player_controller.js   # Persistent YouTube IFrame API mini-player & queue controls
├── models/
│   ├── disc.rb                        # Validations, vinyl/cd enum, YouTube URL parsing, search scopes, Active Storage cover
│   └── user.rb                        # Authentication & user-owned collection
├── services/
│   ├── disc_cover_scanner.rb          # Gemini vision API client with retry & model fallback
│   ├── youtube_album_finder.rb        # YouTube Data API v3 tracklist lookup & manual video/playlist resolution
│   ├── disc_collection_exporter.rb    # Export orchestrator & format/layout validation
│   └── disc_collection_exporter/
│       ├── csv_builder.rb             # UTF-8 BOM CSV builder
│       ├── xlsx_builder.rb            # caxlsx Excel builder
│       ├── pdf_builder.rb             # PrawnPDF tabular list builder (A4 landscape)
│       └── pdf_covers_builder.rb      # PrawnPDF covers gallery builder (A4 portrait, 6/page)
└── views/layouts/
    ├── _sidebar.html.erb              # Desktop sidebar & mobile drawer navigation with live counts
    ├── _theme_toggle.html.erb         # Light/dark mode toggle control
    └── _mini_player.html.erb          # Turbo-permanent bottom YouTube player bar & PiP viewport
```
