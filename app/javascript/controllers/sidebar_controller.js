import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["drawer", "backdrop"]

  connect() {
    this.isOpen = false
    this.handleBeforeVisit = this.close.bind(this)
    document.addEventListener("turbo:before-visit", this.handleBeforeVisit)
  }

  disconnect() {
    document.removeEventListener("turbo:before-visit", this.handleBeforeVisit)
    document.body.classList.remove("overflow-hidden")
  }

  open() {
    if (this.isOpen) return
    this.isOpen = true

    this.backdropTarget.classList.remove("hidden")
    this.drawerTarget.classList.remove("-translate-x-full")
    this.drawerTarget.setAttribute("aria-hidden", "false")
    document.body.classList.add("overflow-hidden")
  }

  close() {
    if (!this.isOpen) return
    this.isOpen = false

    this.backdropTarget.classList.add("hidden")
    this.drawerTarget.classList.add("-translate-x-full")
    this.drawerTarget.setAttribute("aria-hidden", "true")
    document.body.classList.remove("overflow-hidden")
  }

  toggle() {
    if (this.isOpen) {
      this.close()
    } else {
      this.open()
    }
  }
}
