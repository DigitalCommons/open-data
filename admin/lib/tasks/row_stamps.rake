# bin/rails row_stamps:backfill           date sources whose latest download has no dates
# bin/rails row_stamps:backfill FORCE=1   re-date every source from its archives
namespace :row_stamps do
  desc "Date the rows of each source's latest download from its archived history"
  task backfill: :environment do
    force = ENV["FORCE"].present?
    DataSource.order(:directory).each do |source|
      puts "#{source.directory}: #{RowStamps::Backfill.new(source, force: force).call.to_s.tr('_', ' ')}"
    end
  end
end
