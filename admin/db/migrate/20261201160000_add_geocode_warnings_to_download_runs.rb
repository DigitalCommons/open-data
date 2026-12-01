class AddGeocodeWarningsToDownloadRuns < ActiveRecord::Migration[8.1]
  def change
    add_column :download_runs, :geocode_warnings, :integer
  end
end
