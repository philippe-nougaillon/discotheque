import { Controller } from "@hotwired/stimulus"

let youtubeApiPromise = null

function loadYouTubeIframeApi() {
  if (window.YT && window.YT.Player) {
    return Promise.resolve(window.YT)
  }

  if (youtubeApiPromise) {
    return youtubeApiPromise
  }

  youtubeApiPromise = new Promise((resolve, reject) => {
    const previousReady = window.onYouTubeIframeAPIReady
    window.onYouTubeIframeAPIReady = () => {
      if (typeof previousReady === "function") previousReady()
      resolve(window.YT)
    }

    const script = document.createElement("script")
    script.src = "https://www.youtube.com/iframe_api"
    script.async = true
    script.onerror = () => {
      youtubeApiPromise = null
      reject(new Error("Impossible de charger le lecteur YouTube."))
    }
    document.head.appendChild(script)
  })

  return youtubeApiPromise
}

export default class extends Controller {
  static targets = [
    "bar",
    "videoPanel",
    "iframeHost",
    "thumbnail",
    "trackTitle",
    "subtitle",
    "discLink",
    "youtubeLink",
    "playIcon",
    "pauseIcon",
    "prevButton",
    "nextButton",
    "progress",
    "currentTime",
    "duration",
    "volume",
    "volumeOnIcon",
    "volumeOffIcon",
    "videoSizeLabel",
    "noticeBox",
    "noticeText",
    "noticeEditLink",
    "noticeYoutubeLink"
  ]

  connect() {
    this.player = null
    this.playerReady = false
    this.pendingAction = null
    this.progressTimer = null
    this.noticeTimer = null

    this.discId = null
    this.discTitle = ""
    this.artist = ""
    this.discUrl = "#"
    this.coverUrl = null
    this.searchUrl = "https://www.youtube.com"
    this.tracks = []
    this.playlistId = null
    this.currentIndex = 0
    this.isPlaying = false
    this.isCompactVideo = false
    this.isSeeking = false
    this.consecutiveErrors = 0

    this.boundPlayTracks = (event) => this.handlePlayTracks(event.detail)
    this.boundTogglePlay = () => this.togglePlay()
    this.boundShowNotice = (event) => this.showNotice(event.detail)
    this.boundBroadcastState = () => this.broadcastState()

    window.addEventListener("discotheque:play-tracks", this.boundPlayTracks)
    window.addEventListener("discotheque:toggle-play", this.boundTogglePlay)
    window.addEventListener("discotheque:player-notice", this.boundShowNotice)
    window.addEventListener("discotheque:request-player-state", this.boundBroadcastState)
  }

  disconnect() {
    window.removeEventListener("discotheque:play-tracks", this.boundPlayTracks)
    window.removeEventListener("discotheque:toggle-play", this.boundTogglePlay)
    window.removeEventListener("discotheque:player-notice", this.boundShowNotice)
    window.removeEventListener("discotheque:request-player-state", this.boundBroadcastState)
    this.stopProgressLoop()
    clearTimeout(this.noticeTimer)
    document.body.classList.remove("pb-28")
  }

  async handlePlayTracks(detail) {
    if (!detail) return

    this.hideNotice()
    this.discId = Number(detail.discId) || null
    this.discTitle = detail.discTitle || ""
    this.artist = detail.artist || ""
    this.discUrl = detail.discUrl || "#"
    this.coverUrl = detail.coverUrl || null
    this.searchUrl = detail.searchUrl || "https://www.youtube.com"
    this.tracks = Array.isArray(detail.tracks) ? detail.tracks : []
    this.playlistId = detail.playlistId || null
    this.currentIndex = Math.max(0, Math.min(Number(detail.startIndex) || 0, Math.max(0, this.tracks.length - 1)))
    this.consecutiveErrors = 0

    if (this.tracks.length === 0 && !this.playlistId) {
      this.showNotice({
        message: "Aucun extrait YouTube disponible pour cet album.",
        editUrl: detail.editUrl,
        searchUrl: this.searchUrl
      })
      return
    }

    this.openPlayerUI()
    this.updateTrackMetadata()
    this.updateNavigationButtons()

    try {
      await this.ensurePlayer()
      this.loadCurrentMedia()
    } catch (error) {
      this.showNotice({
        message: error.message || "Impossible d'initialiser le lecteur YouTube.",
        searchUrl: this.searchUrl
      })
    }
  }

  openPlayerUI() {
    this.barTarget.classList.remove("hidden")
    this.videoPanelTarget.classList.remove("hidden")
    document.body.classList.add("pb-28")
  }

  async ensurePlayer() {
    if (this.player && this.playerReady) return

    const YT = await loadYouTubeIframeApi()
    if (this.player) return

    return new Promise((resolve) => {
      const mount = document.createElement("div")
      this.iframeHostTarget.replaceChildren(mount)

      this.player = new YT.Player(mount, {
        width: "100%",
        height: "100%",
        playerVars: {
          autoplay: 1,
          controls: 1,
          rel: 0,
          modestbranding: 1,
          playsinline: 1,
          origin: window.location.origin
        },
        events: {
          onReady: () => {
            this.playerReady = true
            if (this.hasVolumeTarget) {
              this.player.setVolume(Number(this.volumeTarget.value) || 80)
            }
            resolve()
          },
          onStateChange: (event) => this.onPlayerStateChange(event),
          onError: (event) => this.onPlayerError(event)
        }
      })
    })
  }

  loadCurrentMedia() {
    if (!this.player || !this.playerReady) return

    this.resetProgress()

    if (this.tracks.length > 0) {
      const track = this.currentTrack()
      if (!track) return
      this.player.loadVideoById({ videoId: track.video_id })
    } else if (this.playlistId) {
      this.player.loadPlaylist({
        list: this.playlistId,
        listType: "playlist",
        index: 0
      })
    }

    this.updateTrackMetadata()
    this.broadcastState()
  }

  onPlayerStateChange(event) {
    const YTState = window.YT?.PlayerState
    if (!YTState) return

    if (event.data === YTState.PLAYING) {
      this.isPlaying = true
      this.consecutiveErrors = 0
      this.startProgressLoop()
      this.syncPlayPauseIcons()
      this.updatePlaylistMetadataIfNeeded()
      this.broadcastState()
    } else if (event.data === YTState.PAUSED) {
      this.isPlaying = false
      this.stopProgressLoop()
      this.syncPlayPauseIcons()
      this.broadcastState()
    } else if (event.data === YTState.ENDED) {
      this.isPlaying = false
      this.stopProgressLoop()
      if (this.tracks.length > 0 && this.currentIndex < this.tracks.length - 1) {
        this.currentIndex += 1
        this.loadCurrentMedia()
      } else {
        this.syncPlayPauseIcons()
        this.broadcastState()
      }
    }
  }

  onPlayerError(event) {
    this.isPlaying = false
    this.stopProgressLoop()
    this.syncPlayPauseIcons()

    this.consecutiveErrors += 1
    const canTryNext = this.tracks.length > 1 && this.consecutiveErrors < this.tracks.length

    if (canTryNext) {
      this.currentIndex = (this.currentIndex + 1) % this.tracks.length
      this.loadCurrentMedia()
      return
    }

    const blockedEmbed = event?.data === 101 || event?.data === 150
    const message = blockedEmbed
      ? "Cette vidéo YouTube bloque la lecture intégrée. Vous pouvez l'ouvrir directement sur YouTube."
      : "Impossible de lire cet extrait YouTube."

    this.showNotice({
      message,
      searchUrl: this.currentTrack()?.youtube_url || this.searchUrl
    })
    this.broadcastState()
  }

  togglePlay() {
    if (!this.player || !this.playerReady) return

    if (this.isPlaying) {
      this.player.pauseVideo()
    } else {
      this.player.playVideo()
    }
  }

  previous() {
    if (!this.player || !this.playerReady) return

    if (this.tracks.length > 0) {
      const elapsed = Number(this.player.getCurrentTime?.() || 0)
      if (elapsed > 3 || this.currentIndex === 0) {
        this.player.seekTo(0, true)
      } else {
        this.currentIndex -= 1
        this.loadCurrentMedia()
      }
    } else if (this.playlistId) {
      this.player.previousVideo()
    }
  }

  next() {
    if (!this.player || !this.playerReady) return

    if (this.tracks.length > 0) {
      if (this.currentIndex < this.tracks.length - 1) {
        this.currentIndex += 1
        this.loadCurrentMedia()
      }
    } else if (this.playlistId) {
      this.player.nextVideo()
    }
  }

  seekStart() {
    this.isSeeking = true
  }

  seek(event) {
    this.isSeeking = false
    if (!this.player || !this.playerReady) return

    const duration = Number(this.player.getDuration?.() || 0)
    if (duration <= 0) return

    const ratio = Number(event.target.value) / 1000
    const targetSeconds = duration * ratio
    this.player.seekTo(targetSeconds, true)
    this.currentTimeTarget.textContent = this.formatSeconds(targetSeconds)
  }

  setVolume(event) {
    if (!this.player || !this.playerReady) return

    const level = Number(event.target.value)
    if (level === 0) {
      this.player.mute()
    } else {
      this.player.unMute()
      this.player.setVolume(level)
    }
    this.syncVolumeIcons(level === 0)
  }

  toggleMute() {
    if (!this.player || !this.playerReady) return

    if (this.player.isMuted()) {
      this.player.unMute()
      if (Number(this.volumeTarget.value) === 0) {
        this.volumeTarget.value = 70
        this.player.setVolume(70)
      }
      this.syncVolumeIcons(false)
    } else {
      this.player.mute()
      this.syncVolumeIcons(true)
    }
  }

  toggleVideoSize() {
    this.isCompactVideo = !this.isCompactVideo
    this.videoPanelTarget.classList.toggle("w-52", this.isCompactVideo)
    this.videoPanelTarget.classList.toggle("w-64", !this.isCompactVideo)
    this.videoPanelTarget.classList.toggle("sm:w-80", !this.isCompactVideo)
    if (this.hasVideoSizeLabelTarget) {
      this.videoSizeLabelTarget.textContent = this.isCompactVideo ? "Agrandir la vidéo" : "Réduire la vidéo"
    }
  }

  close() {
    this.stopProgressLoop()
    if (this.player && this.playerReady) {
      this.player.stopVideo()
    }
    this.isPlaying = false
    this.discId = null
    this.tracks = []
    this.playlistId = null

    this.barTarget.classList.add("hidden")
    this.videoPanelTarget.classList.add("hidden")
    this.hideNotice()
    document.body.classList.remove("pb-28")
    this.syncPlayPauseIcons()
    this.broadcastState()
  }

  showNotice({ message, editUrl, searchUrl } = {}) {
    if (!message) return

    clearTimeout(this.noticeTimer)
    this.noticeTextTarget.textContent = message

    if (editUrl) {
      this.noticeEditLinkTarget.href = editUrl
      this.noticeEditLinkTarget.classList.remove("hidden")
    } else {
      this.noticeEditLinkTarget.classList.add("hidden")
    }

    if (searchUrl) {
      this.noticeYoutubeLinkTarget.href = searchUrl
      this.noticeYoutubeLinkTarget.classList.remove("hidden")
    } else {
      this.noticeYoutubeLinkTarget.classList.add("hidden")
    }

    this.noticeBoxTarget.classList.remove("hidden")
    this.noticeTimer = setTimeout(() => this.hideNotice(), 9000)
  }

  hideNotice() {
    clearTimeout(this.noticeTimer)
    this.noticeBoxTarget.classList.add("hidden")
  }

  currentTrack() {
    return this.tracks[this.currentIndex] || null
  }

  updateTrackMetadata() {
    const track = this.currentTrack()

    if (track) {
      this.trackTitleTarget.textContent = track.title || this.discTitle
      this.subtitleTarget.textContent = [this.artist, this.discTitle].filter(Boolean).join(" — ")
      this.thumbnailTarget.src = this.coverUrl || track.thumbnail_url || ""
      this.thumbnailTarget.alt = track.title || this.discTitle
      this.youtubeLinkTarget.href = track.youtube_url || this.searchUrl
    } else {
      this.trackTitleTarget.textContent = this.discTitle || "Playlist YouTube"
      this.subtitleTarget.textContent = this.artist || "YouTube"
      this.thumbnailTarget.src = this.coverUrl || ""
      this.thumbnailTarget.alt = this.discTitle || "Playlist YouTube"
      this.youtubeLinkTarget.href = this.playlistId
        ? `https://www.youtube.com/playlist?list=${this.playlistId}`
        : this.searchUrl
    }

    this.thumbnailTarget.classList.toggle("hidden", !this.thumbnailTarget.getAttribute("src"))
    this.discLinkTarget.href = this.discUrl
    this.updateNavigationButtons()
  }

  updatePlaylistMetadataIfNeeded() {
    if (this.tracks.length > 0 || !this.player?.getVideoData) return

    const data = this.player.getVideoData()
    if (data?.title) {
      this.trackTitleTarget.textContent = data.title
    }
    if (data?.video_id) {
      this.youtubeLinkTarget.href = `https://www.youtube.com/watch?v=${data.video_id}`
    }
  }

  updateNavigationButtons() {
    const hasQueueNav = this.tracks.length > 1 || Boolean(this.playlistId)
    this.prevButtonTarget.disabled = !hasQueueNav
    this.nextButtonTarget.disabled = this.tracks.length > 0 ? this.currentIndex >= this.tracks.length - 1 : !this.playlistId
  }

  startProgressLoop() {
    this.stopProgressLoop()
    this.updateProgress()
    this.progressTimer = setInterval(() => this.updateProgress(), 250)
  }

  stopProgressLoop() {
    if (this.progressTimer) {
      clearInterval(this.progressTimer)
      this.progressTimer = null
    }
  }

  resetProgress() {
    this.progressTarget.value = 0
    this.currentTimeTarget.textContent = "0:00"
    this.durationTarget.textContent = this.currentTrack()?.duration_label || "0:00"
  }

  updateProgress() {
    if (!this.player || !this.playerReady || this.isSeeking) return

    const current = Number(this.player.getCurrentTime?.() || 0)
    const duration = Number(this.player.getDuration?.() || 0)

    this.currentTimeTarget.textContent = this.formatSeconds(current)
    if (duration > 0) {
      this.durationTarget.textContent = this.formatSeconds(duration)
      this.progressTarget.value = Math.min(1000, Math.round((current / duration) * 1000))
    }
  }

  syncPlayPauseIcons() {
    this.playIconTarget.classList.toggle("hidden", this.isPlaying)
    this.pauseIconTarget.classList.toggle("hidden", !this.isPlaying)
  }

  syncVolumeIcons(muted) {
    this.volumeOnIconTarget.classList.toggle("hidden", muted)
    this.volumeOffIconTarget.classList.toggle("hidden", !muted)
  }

  broadcastState() {
    const activeVideoId = this.currentTrack()?.video_id || this.player?.getVideoData?.()?.video_id || null
    window.dispatchEvent(new CustomEvent("discotheque:player-state", {
      detail: {
        discId: this.discId,
        videoId: activeVideoId,
        playing: this.isPlaying
      }
    }))
  }

  formatSeconds(totalSeconds) {
    const safe = Math.max(0, Math.floor(totalSeconds || 0))
    const hours = Math.floor(safe / 3600)
    const minutes = Math.floor((safe % 3600) / 60)
    const seconds = safe % 60

    if (hours > 0) {
      return `${hours}:${String(minutes).padStart(2, "0")}:${String(seconds).padStart(2, "0")}`
    }
    return `${minutes}:${String(seconds).padStart(2, "0")}`
  }
}
