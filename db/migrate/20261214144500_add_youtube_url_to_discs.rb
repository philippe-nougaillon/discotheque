class AddYoutubeUrlToDiscs < ActiveRecord::Migration[8.1]
  def change
    add_column :discs, :youtube_url, :string
  end
end
