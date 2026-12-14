import { Controller } from "@hotwired/stimulus"

const STORAGE_KEY = "discotheque-theme"
const THEME_EVENT = "discotheque:theme-change"

export default class extends Controller {
  static targets = ["sunIcon", "moonIcon", "label", "button"]

  connect() {
    this.mediaQuery = window.matchMedia("(prefers-color-scheme: dark)")
    this.handleMediaChange = this.onMediaChange.bind(this)
    this.handleThemeSync = this.syncUI.bind(this)

    this.mediaQuery.addEventListener("change", this.handleMediaChange)
    window.addEventListener(THEME_EVENT, this.handleThemeSync)

    this.syncUI()
  }

  disconnect() {
    this.mediaQuery?.removeEventListener("change", this.handleMediaChange)
    window.removeEventListener(THEME_EVENT, this.handleThemeSync)
  }

  toggle() {
    const nextDark = !document.documentElement.classList.contains("dark")
    try {
      localStorage.setItem(STORAGE_KEY, nextDark ? "dark" : "light")
    } catch {
      // Ignore storage errors in private browsing modes
    }

    this.applyDark(nextDark)
    window.dispatchEvent(new CustomEvent(THEME_EVENT))
  }

  onMediaChange(event) {
    let saved = null
    try {
      saved = localStorage.getItem(STORAGE_KEY)
    } catch {
      saved = null
    }

    if (!saved) {
      this.applyDark(event.matches)
      this.syncUI()
    }
  }

  applyDark(isDark) {
    document.documentElement.classList.toggle("dark", isDark)
    document.documentElement.style.colorScheme = isDark ? "dark" : "light"
  }

  syncUI() {
    const isDark = document.documentElement.classList.contains("dark")

    if (this.hasSunIconTarget) {
      this.sunIconTarget.classList.toggle("hidden", !isDark)
    }
    if (this.hasMoonIconTarget) {
      this.moonIconTarget.classList.toggle("hidden", isDark)
    }
    if (this.hasLabelTarget) {
      this.labelTarget.textContent = isDark ? "Mode clair" : "Mode sombre"
    }
    if (this.hasButtonTarget) {
      this.buttonTarget.setAttribute("aria-pressed", String(isDark))
      this.buttonTarget.setAttribute(
        "aria-label",
        isDark ? "Passer en mode clair" : "Passer en mode sombre"
      )
      this.buttonTarget.title = isDark ? "Passer en mode clair" : "Passer en mode sombre"
    }
  }
}
