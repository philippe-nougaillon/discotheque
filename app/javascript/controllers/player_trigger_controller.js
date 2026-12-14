import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = {
    discId: Number,
    videoId: String,
    index: { type: Number, default: 0 },
    previewUrl: String,
    payload: Object
  }

  static targets = ["playIcon", "pauseIcon", "spinner", "label"]

  connect() {
    this.loading = false
    this.activeState = { discId: null, videoId: null, playing: false }

    this.boundPlayerState = (event) => {
      this.activeState = event.detail || { discId: null, videoId: null, playing: false }
      this.syncState()
    }

    window.addEventListener("discotheque:player-state", this.boundPlayerState)
    window.dispatchEvent(new CustomEvent("discotheque:request-player-state"))
  }

  disconnect() {
    window.removeEventListener("discotheque:player-state", this.boundPlayerState)
  }

  async play(event) {
    event?.preventDefault()
    event?.stopPropagation()

    if (this.loading) return

    if (this.isCurrentlyActive()) {
      window.dispatchEvent(new CustomEvent("discotheque:toggle-play"))
      return
    }

    if (this.hasPayloadValue && this.payloadValue) {
      window.dispatchEvent(new CustomEvent("discotheque:play-tracks", {
        detail: {
          ...this.payloadValue,
          startIndex: this.indexValue
        }
      }))
      return
    }

    if (!this.hasPreviewUrlValue || !this.previewUrlValue) return

    this.setLoading(true)
    try {
      const response = await fetch(this.previewUrlValue, {
        headers: { Accept: "application/json" }
      })
      const data = await response.json().catch(() => ({}))

      if (!response.ok) {
        window.dispatchEvent(new CustomEvent("discotheque:player-notice", {
          detail: {
            message: data.error || "Impossible de charger un extrait YouTube pour cet album.",
            editUrl: data.edit_url,
            searchUrl: data.search_url
          }
        }))
        return
      }

      window.dispatchEvent(new CustomEvent("discotheque:play-tracks", {
        detail: {
          discId: data.disc_id,
          discTitle: data.title,
          artist: data.artist,
          discUrl: data.disc_url,
          editUrl: data.edit_url,
          coverUrl: data.cover_url,
          searchUrl: data.search_url,
          playlistId: data.playlist_id,
          tracks: data.tracks || [],
          startIndex: 0
        }
      }))
    } catch {
      window.dispatchEvent(new CustomEvent("discotheque:player-notice", {
        detail: {
          message: "Erreur réseau lors de la recherche d'extrait YouTube."
        }
      }))
    } finally {
      this.setLoading(false)
    }
  }

  isCurrentlyActive() {
    if (!this.activeState.discId) return false

    if (this.hasVideoIdValue && this.videoIdValue) {
      return this.activeState.discId === this.discIdValue && this.activeState.videoId === this.videoIdValue
    }

    return this.activeState.discId === this.discIdValue
  }

  setLoading(state) {
    this.loading = state
    if (this.hasSpinnerTarget) {
      this.spinnerTarget.classList.toggle("hidden", !state)
    }
    this.syncState()
  }

  syncState() {
    const isPlayingThis = !this.loading && this.isCurrentlyActive() && this.activeState.playing

    if (this.hasPlayIconTarget) {
      this.playIconTarget.classList.toggle("hidden", this.loading || isPlayingThis)
    }
    if (this.hasPauseIconTarget) {
      this.pauseIconTarget.classList.toggle("hidden", this.loading || !isPlayingThis)
    }
    if (this.hasLabelTarget) {
      this.labelTarget.textContent = isPlayingThis ? "Pause" : "Écouter"
    }

    this.element.dataset.playing = String(isPlayingThis)
  }
}
