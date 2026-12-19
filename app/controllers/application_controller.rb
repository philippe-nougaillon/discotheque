class ApplicationController < ActionController::Base
  include Authentication
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  helper_method :collection_counts

  private
    def collection_counts
      @collection_counts ||= begin
        return { total: 0, vinyl: 0, cd: 0 } unless Current.user

        counts = Current.user.discs.group(:media_format).count
        vinyl = counts["vinyl"].to_i
        cd = counts["cd"].to_i
        { total: vinyl + cd, vinyl: vinyl, cd: cd }
      end
    end
end
