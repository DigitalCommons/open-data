require "test_helper"

class DiscardUnchangedDownloadsTest < ActiveSupport::TestCase
  include OpenDataTestHelper

  setup do
    setup_open_data_env
    @source = data_sources(:alpha)
    @source.download_runs.destroy_all
  end

  teardown { teardown_open_data_env }

  def archived(csv)
    archive_standard_csv(@source, csv).tap do |run|
      run.update!(rows_added: 0, rows_removed: 0, rows_changed: 0, created_at: Time.current)
      sleep 0.01
    end
  end

  test "discards downloads whose rows match the previous kept one, ignoring dates and empty-field quoting" do
    first = archived("Identifier,Name,Website,Created At,Updated At\n1,One,,2026-10-01T00:00:00Z,2026-10-01T00:00:00Z\n")
    same = archived("Identifier,Name,Website,Created At,Updated At\n1,\"One\",\"\",2026-10-01T00:00:00Z,2026-10-02T00:00:00Z\n")
    same_again = archived("Identifier,Name,Website,Created At,Updated At\n1,One,,2026-10-01T00:00:00Z,2026-10-03T00:00:00Z\n")
    changed = archived("Identifier,Name,Website,Created At,Updated At\n1,Uno,,2026-10-01T00:00:00Z,2026-10-04T00:00:00Z\n")
    same_dir = same.archive_path

    assert_equal({ discarded: 2, kept: 2 }, DiscardUnchangedDownloads.new(@source).call)

    [ same, same_again ].each do |run|
      run.reload
      assert run.no_changes?
      assert_nil run.archive_path
      assert_match(/identical to previous download; archive discarded/, run.log)
    end
    assert_not Dir.exist?(same_dir)
    [ first, changed ].each do |run|
      run.reload
      assert run.succeeded?
      assert File.file?(run.standard_csv_path)
    end
  end

  test "a change in row order or a repeated Identifier is not a duplicate" do
    archived("Identifier,Name\n1,One\n2,Two\n")
    reordered = archived("Identifier,Name\n2,Two\n1,One\n")
    duplicated = archived("Identifier,Name\n2,Two\n1,One\n1,One\n")

    assert_equal({ discarded: 1, kept: 2 }, DiscardUnchangedDownloads.new(@source).call)
    assert reordered.reload.no_changes?, "same rows in another order are the same download"
    assert duplicated.reload.succeeded?, "an extra row is a change even if its Identifier repeats"
  end

  test "the first archived download is always kept" do
    only = archived("Identifier,Name\n1,One\n")
    assert_equal({ discarded: 0, kept: 1 }, DiscardUnchangedDownloads.new(@source).call)
    assert only.reload.succeeded?
  end
end
