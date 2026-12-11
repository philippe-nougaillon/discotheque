class DiscExportsController < ApplicationController
  def show
    format_filter = params[:format_filter].to_s
    query = params[:q].to_s
    layout = params[:layout].to_s.presence
    requested_format = params[:format].presence || request.format.symbol

    discs = Current.user.discs
                   .by_media_format(format_filter)
                   .search(query)
                   .recent_first
    discs = discs.with_attached_cover if layout == "covers"

    result = DiscCollectionExporter.new(
      discs: discs,
      format: requested_format,
      user: Current.user,
      filters: { query: query, format_filter: format_filter },
      layout: layout
    ).call

    send_data result.data,
              filename: result.filename,
              type: result.content_type,
              disposition: "attachment"
  rescue DiscCollectionExporter::UnsupportedFormatError
    redirect_to discs_path(filter_params(query, format_filter)),
                alert: "Format d'exportation non pris en charge. Choisissez CSV, Excel ou PDF."
  rescue DiscCollectionExporter::EmptyCollectionError
    message = if query.present? || format_filter.present?
      "Aucun disque ne correspond aux filtres actuels pour l'exportation."
    else
      "Votre collection est vide, aucun disque à exporter."
    end

    redirect_to discs_path(filter_params(query, format_filter)), alert: message
  end

  private
    def filter_params(query, format_filter)
      {
        q: query.presence,
        format_filter: format_filter.presence
      }.compact
    end
end
