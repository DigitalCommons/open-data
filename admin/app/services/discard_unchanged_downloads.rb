require "csv"

# Removes the archives of a source's downloads whose rows match the previous
# kept download, marking them no_changes, as DataSourceRunner does for a
# download whose output is byte-identical. Rows are compared without their
# Created At and Updated At dates and with empty and missing fields alike,
# so downloads archived before those comparisons were right are found too.
# Row order is ignored; the first archived download is always kept.
class DiscardUnchangedDownloads
  def initialize(source)
    @source = source
  end

  # { discarded: n, kept: n }
  def call
    result = { discarded: 0, kept: 0 }
    previous = nil
    @source.download_runs.succeeded.order(:created_at).select(&:standard_csv_path).each do |run|
      if previous && rows(previous.standard_csv_path) == rows(run.standard_csv_path)
        FileUtils.remove_entry(run.archive_path)
        run.append_log("Converted output identical to previous download; archive discarded.\n")
        run.update!(archive_path: nil, status: :no_changes)
        result[:discarded] += 1
      else
        previous = run
        result[:kept] += 1
      end
    end
    result
  end

  private

  # The file's rows as sorted field lists, without dates.
  def rows(path)
    CSV.foreach(path, headers: true, encoding: "UTF-8").map do |row|
      RowStamps.strip(row.to_h).map { |field, value| [ field, value.to_s ] }.sort
    end.sort
  end
end
