# Maintenance for the archived downloads and builds:
#
#   bin/rails downloads:discard_unchanged   drop archives of no-change downloads
#   bin/rails downloads:rewrite_diffs       redo every diff.txt in the current format
#
# Run discard_unchanged before row_stamps:backfill FORCE=1, since the
# backfill writes its result over the latest kept archive.
namespace :downloads do
  desc "Discard the archives of downloads whose rows match the previous download, marking them no_changes"
  task discard_unchanged: :environment do
    DataSource.order(:directory).each do |source|
      result = DiscardUnchangedDownloads.new(source).call
      puts "#{source.directory}: #{result[:discarded]} discarded, #{result[:kept]} kept"
    end
  end

  desc "Rewrite every archived diff.txt and diff summary in the current format"
  task rewrite_diffs: :environment do
    DataSource.order(:directory).each do |source|
      puts "#{source.directory}: #{RewriteDiffs.runs(source)} downloads"
    end
    Project.order(:key).each do |project|
      puts "#{project.key}: #{RewriteDiffs.builds(project)} builds"
    end
  end
end
