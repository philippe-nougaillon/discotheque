class CreateDiscs < ActiveRecord::Migration[8.1]
  def change
    create_table :discs do |t|
      t.references :user, null: false, foreign_key: true
      t.string :title, null: false
      t.string :artist, null: false
      t.integer :media_format, null: false, default: 0
      t.integer :release_year
      t.string :genre
      t.string :label
      t.text :notes

      t.timestamps
    end

    add_index :discs, %i[ user_id media_format ]
    add_index :discs, %i[ user_id created_at ]
  end
end
