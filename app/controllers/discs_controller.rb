class DiscsController < ApplicationController
  before_action :set_disc, only: %i[ show edit update destroy purge_cover ]

  def index
    @format_filter = params[:format_filter].to_s
    @query = params[:q].to_s

    counts = Current.user.discs.group(:media_format).count
    @vinyl_count = counts["vinyl"].to_i
    @cd_count = counts["cd"].to_i
    @total_count = @vinyl_count + @cd_count

    @discs = Current.user.discs
                    .with_attached_cover
                    .by_media_format(@format_filter)
                    .search(@query)
                    .recent_first
  end

  def show
  end

  def new
    @disc = Current.user.discs.new(media_format: :vinyl)
  end

  def create
    @disc = Current.user.discs.new(disc_params)
    if @disc.save
      redirect_to @disc, notice: "Le disque « #{@disc.title} » a été ajouté à votre collection."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @disc.update(disc_params)
      redirect_to @disc, notice: "Le disque « #{@disc.title} » a été mis à jour."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    title = @disc.title
    @disc.destroy
    redirect_to discs_path, status: :see_other, notice: "Le disque « #{title} » a été supprimé de votre collection."
  end

  def purge_cover
    @disc.cover.purge if @disc.cover.attached?
    redirect_to edit_disc_path(@disc), status: :see_other, notice: "La pochette a été supprimée."
  end

  private
    def set_disc
      @disc = Current.user.discs.find(params[:id])
    end

    def disc_params
      params.require(:disc).permit(
        :title,
        :artist,
        :media_format,
        :release_year,
        :genre,
        :label,
        :notes,
        :cover
      )
    end
end
