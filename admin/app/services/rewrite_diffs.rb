# Recomputes the archived diff.txt and the stored diff summary and counts of
# every succeeded download run or project build, each against the previous
# archived one, so older archives carry the current CsvDiff format.
class RewriteDiffs
  def self.runs(source)
    rewrite(source.download_runs.succeeded.order(:created_at).select(&:standard_csv_path), :standard_csv_path)
  end

  def self.builds(project)
    rewrite(project.project_builds.succeeded.order(:created_at).select(&:csv_path), :csv_path)
  end

  # Returns how many records were rewritten.
  def self.rewrite(records, csv)
    previous = nil
    records.each do |record|
      diff = CsvDiff.call(previous, record.public_send(csv))
      File.write(File.join(record.archive_path, "diff.txt"), diff.detail)
      attributes = { rows_added: diff.added, rows_removed: diff.removed, rows_changed: diff.changed, diff_summary: diff.summary }
      attributes[:row_count] = diff.rows if record.has_attribute?(:row_count)
      record.update!(attributes)
      previous = record.public_send(csv)
    end
    records.size
  end
  private_class_method :rewrite
end
