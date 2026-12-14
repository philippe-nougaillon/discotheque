import { Controller } from "@hotwired/stimulus"

const MAX_CAPTURE_DIMENSION = 1600
const MAX_FILE_SIZE_BYTES = 5 * 1024 * 1024

export default class extends Controller {
  static values = {
    url: String
  }

  static targets = [
    "cameraSection",
    "video",
    "canvas",
    "filePicker",
    "previewSection",
    "previewImage",
    "statusBox",
    "statusText",
    "spinner",
    "reanalyzeButton",
    "title",
    "artist",
    "releaseYear",
    "genre",
    "label",
    "coverInput",
    "formatVinyl",
    "formatCd"
  ]

  connect() {
    this.stream = null
    this.currentFile = null
    this.previewObjectUrl = null
    this.isScanning = false
  }

  disconnect() {
    this.closeCamera()
    this.revokePreviewUrl()
  }

  triggerFilePicker() {
    this.filePickerTarget.value = ""
    this.filePickerTarget.click()
  }

  handleFileSelect(event) {
    const file = event.target.files?.[0]
    if (!file) return

    this.closeCamera()
    this.attachAndAnalyze(file)
  }

  async openCamera() {
    if (!navigator.mediaDevices?.getUserMedia) {
      this.showStatus(
        "Votre navigateur ne permet pas l'accès direct à la caméra. Utilisez « Choisir une photo ».",
        "warning"
      )
      return
    }

    this.closeCamera()
    this.hideStatus()

    try {
      this.stream = await this.requestCameraStream()
      this.videoTarget.srcObject = this.stream
      await this.videoTarget.play()
      this.cameraSectionTarget.classList.remove("hidden")
    } catch (error) {
      this.closeCamera()
      const message = error?.name === "NotAllowedError"
        ? "L'accès à la caméra a été refusé. Autorisez la caméra ou utilisez « Choisir une photo »."
        : "Impossible d'ouvrir la caméra. Utilisez « Choisir une photo »."
      this.showStatus(message, "error")
    }
  }

  closeCamera() {
    if (this.stream) {
      this.stream.getTracks().forEach((track) => track.stop())
      this.stream = null
    }
    if (this.hasVideoTarget) {
      this.videoTarget.srcObject = null
    }
    if (this.hasCameraSectionTarget) {
      this.cameraSectionTarget.classList.add("hidden")
    }
  }

  capturePhoto() {
    const video = this.videoTarget
    if (!video.videoWidth || !video.videoHeight) {
      this.showStatus("La caméra n'est pas encore prête. Réessayez dans un instant.", "warning")
      return
    }

    const scale = Math.min(1, MAX_CAPTURE_DIMENSION / Math.max(video.videoWidth, video.videoHeight))
    const width = Math.round(video.videoWidth * scale)
    const height = Math.round(video.videoHeight * scale)

    const canvas = this.canvasTarget
    canvas.width = width
    canvas.height = height
    canvas.getContext("2d").drawImage(video, 0, 0, width, height)

    canvas.toBlob(
      (blob) => {
        if (!blob) {
          this.showStatus("Échec de la capture photo. Réessayez.", "error")
          return
        }

        const file = new File([blob], "pochette-scan.jpg", { type: "image/jpeg" })
        this.closeCamera()
        this.attachAndAnalyze(file)
      },
      "image/jpeg",
      0.88
    )
  }

  reanalyze() {
    if (this.currentFile) {
      this.analyzeFile(this.currentFile)
    }
  }

  async requestCameraStream() {
    try {
      return await navigator.mediaDevices.getUserMedia({
        video: {
          facingMode: { ideal: "environment" },
          width: { ideal: 1600 },
          height: { ideal: 1600 }
        },
        audio: false
      })
    } catch (error) {
      if (error?.name === "OverconstrainedError" || error?.name === "NotFoundError") {
        return await navigator.mediaDevices.getUserMedia({ video: true, audio: false })
      }
      throw error
    }
  }

  attachAndAnalyze(file) {
    if (file.size > MAX_FILE_SIZE_BYTES) {
      this.showStatus("L'image dépasse 5 Mo. Choisissez une image plus légère.", "error")
      return
    }

    this.currentFile = file
    this.assignFileToCoverInput(file)
    this.showPreview(file)
    this.analyzeFile(file)
  }

  assignFileToCoverInput(file) {
    if (!this.hasCoverInputTarget || typeof DataTransfer === "undefined") return

    const transfer = new DataTransfer()
    transfer.items.add(file)
    this.coverInputTarget.files = transfer.files
  }

  showPreview(file) {
    this.revokePreviewUrl()
    this.previewObjectUrl = URL.createObjectURL(file)
    this.previewImageTarget.src = this.previewObjectUrl
    this.previewSectionTarget.classList.remove("hidden")
  }

  revokePreviewUrl() {
    if (this.previewObjectUrl) {
      URL.revokeObjectURL(this.previewObjectUrl)
      this.previewObjectUrl = null
    }
  }

  async analyzeFile(file) {
    if (this.isScanning) return

    this.isScanning = true
    this.setLoadingState(true)
    this.showStatus("Analyse de la pochette en cours…", "loading")

    const formData = new FormData()
    formData.append("image", file)

    const csrfToken = document.querySelector("meta[name='csrf-token']")?.content

    try {
      const response = await fetch(this.urlValue, {
        method: "POST",
        headers: {
          Accept: "application/json",
          ...(csrfToken ? { "X-CSRF-Token": csrfToken } : {})
        },
        body: formData
      })

      const data = await response.json().catch(() => ({}))

      if (!response.ok) {
        this.showStatus(
          data.error || "Impossible d'analyser cette pochette. Vous pouvez remplir le formulaire manuellement.",
          "error"
        )
        return
      }

      this.applyResult(data)
    } catch {
      this.showStatus(
        "Erreur réseau pendant l'analyse. La photo reste attachée : vous pouvez compléter le formulaire manuellement.",
        "error"
      )
    } finally {
      this.isScanning = false
      this.setLoadingState(false)
    }
  }

  applyResult(data) {
    if (!data.recognized) {
      this.showStatus(
        "Pochette non reconnue automatiquement. La photo reste attachée : complétez le formulaire manuellement.",
        "warning"
      )
      return
    }

    this.fillField(this.titleTarget, data.title)
    this.fillField(this.artistTarget, data.artist)
    this.fillField(this.releaseYearTarget, data.release_year)
    this.fillField(this.genreTarget, data.genre)
    this.fillField(this.labelTarget, data.label)

    if (data.media_format === "vinyl" && this.hasFormatVinylTarget) {
      this.formatVinylTarget.checked = true
    } else if (data.media_format === "cd" && this.hasFormatCdTarget) {
      this.formatCdTarget.checked = true
    }

    const summary = [data.artist, data.title].filter(Boolean).join(" — ")
    if (data.confidence === "high") {
      this.showStatus(
        `Pochette reconnue : ${summary}. Vérifiez les informations ci-dessous puis enregistrez.`,
        "success"
      )
    } else {
      this.showStatus(
        `Identification probable : ${summary}. Vérifiez les champs pré-remplis avant d'enregistrer.`,
        "warning"
      )
    }
  }

  fillField(input, value) {
    if (!input || value === null || value === undefined || value === "") return

    input.value = value
    input.classList.add("ring-2", "ring-emerald-500/40", "border-emerald-500")
    setTimeout(() => {
      input.classList.remove("ring-2", "ring-emerald-500/40", "border-emerald-500")
    }, 2500)
  }

  setLoadingState(loading) {
    if (this.hasSpinnerTarget) {
      this.spinnerTarget.classList.toggle("hidden", !loading)
    }
    if (this.hasReanalyzeButtonTarget) {
      this.reanalyzeButtonTarget.disabled = loading
    }
  }

  hideStatus() {
    this.statusBoxTarget.classList.add("hidden")
  }

  showStatus(message, tone) {
    const styles = {
      loading: "border-am-border bg-am-fill text-am-text",
      success: "border-emerald-500/25 bg-emerald-500/10 text-emerald-700 dark:text-emerald-300",
      warning: "border-amber-500/30 bg-amber-500/10 text-amber-800 dark:text-amber-300",
      error: "border-rose-500/30 bg-rose-500/10 text-rose-700 dark:text-rose-300"
    }

    this.statusBoxTarget.className = `mt-4 flex items-center gap-2.5 rounded-xl border px-4 py-3 text-sm font-medium ${styles[tone] || styles.loading}`
    this.statusTextTarget.textContent = message
  }
}
