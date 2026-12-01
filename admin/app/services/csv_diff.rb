require "csv"

# Compares two standard.csv files keyed on the Identifier column and reports
# added, removed and changed rows. Columns only one file has are reported
# once and left out of the row comparison, so a new column does not make
# every row count as changed. The Created At and Updated At columns (see
# RowStamps) are ignored.
class CsvDiff
  KEY = "Identifier".freeze
  MAX_DETAIL_LINES = 500

  Result = Struct.new(:added, :removed, :changed, :rows, :summary, :detail, keyword_init: true)

  def self.call(old_path, new_path)
    new(old_path, new_path).call
  end

  def initialize(old_path, new_path)
    @old_path = old_path
    @new_path = new_path
  end

  def call
    new_rows = index(@new_path)
    if @old_path.nil?
      return Result.new(added: new_rows.size, removed: 0, changed: 0, rows: new_rows.size,
        summary: "First download: #{new_rows.size} rows.",
        detail: "First download: no previous version to compare against. #{new_rows.size} rows.\n")
    end

    old_rows = index(@old_path)
    new_columns = columns(@new_path)
    old_columns = columns(@old_path)
    columns_added = new_columns - old_columns
    columns_removed = old_columns - new_columns
    common = new_columns & old_columns

    added = new_rows.keys - old_rows.keys
    removed = old_rows.keys - new_rows.keys
    # Changed row key => the common columns whose values differ.
    changed = (new_rows.keys & old_rows.keys).each_with_object({}) do |k, fields|
      differing = common.select { |c| new_rows[k][c] != old_rows[k][c] }
      fields[k] = differing unless differing.empty?
    end

    summary = "#{added.size} added, #{removed.size} removed, #{changed.size} changed " \
              "(#{new_rows.size} rows, was #{old_rows.size})."
    summary += " Columns added: #{columns_added.join(', ')}." if columns_added.any?
    summary += " Columns removed: #{columns_removed.join(', ')}." if columns_removed.any?

    Result.new(
      added: added.size, removed: removed.size, changed: changed.size, rows: new_rows.size,
      summary: summary,
      detail: detail(old_rows, new_rows, added, removed, changed, columns_added, columns_removed)
    )
  end

  private

  def index(path)
    rows = {}
    CSV.foreach(path, headers: true) do |row|
      key = row[KEY] || row.fields.first
      rows[key] = RowStamps.strip(row.to_h)
    end
    rows
  end

  # The column names in the file's header, less the row stamps.
  def columns(path)
    CSV.open(path, encoding: "UTF-8", &:readline).to_a - RowStamps::COLUMNS
  end

  # Column notes and a count of changed rows per set of changed columns come
  # first, then one line per added, removed and changed row (truncated).
  def detail(old_rows, new_rows, added, removed, changed, columns_added, columns_removed)
    head = []
    head << "Columns added: #{columns_added.join(', ')}" if columns_added.any?
    head << "Columns removed: #{columns_removed.join(', ')}" if columns_removed.any?
    if changed.any?
      head << "Changed rows by column:"
      changed.values.tally.sort_by { |fields, count| [ -count, fields ] }.each do |fields, count|
        head << "  #{count} #{count == 1 ? 'row' : 'rows'}: #{fields.join(', ')}"
      end
      head << ""
    end

    lines = []
    added.each { |k| lines << "+ #{k}: #{new_rows[k]['Name']}" }
    removed.each { |k| lines << "- #{k}: #{old_rows[k]['Name']}" }
    changed.each { |k, fields| lines << "~ #{k} (#{new_rows[k]['Name']}): #{fields.join(', ')}" }
    truncated = lines.size > MAX_DETAIL_LINES
    lines = lines.first(MAX_DETAIL_LINES)
    lines << "... truncated, #{added.size + removed.size + changed.size} differences in total" if truncated
    lines << "No differences." if lines.empty? && head.empty?
    (head + lines).join("\n") + "\n"
  end
end
