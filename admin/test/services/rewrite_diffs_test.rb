require "test_helper"

class RewriteDiffsTest < ActiveSupport::TestCase
  include OpenDataTestHelper

  setup do
    setup_open_data_env
    @source = data_sources(:alpha)
    @source.download_runs.destroy_all
    @dir = Pathname.new(Dir.mktmpdir("rewrite-diffs"))
  end

  teardown do
    teardown_open_data_env
    FileUtils.remove_entry(@dir)
  end

  def archived(csv)
    archive_standard_csv(@source, csv).tap do |run|
      File.write(File.join(run.archive_path, "diff.txt"), "old format\n")
      run.update!(diff_summary: "old summary", created_at: Time.current)
      sleep 0.01
    end
  end

  test "rewrites each archived download's diff.txt and summary against the previous archived download" do
    first = archived("Identifier,Name\n1,One\n")
    second = archived("Identifier,Name,Domains\n1,One,one.coop\n2,Two,two.coop\n")

    assert_equal 2, RewriteDiffs.runs(@source)

    first.reload
    assert_equal "First download: 1 rows.", first.diff_summary
    assert_match(/\AFirst download: no previous version/, File.read(first.diff_path))
    assert_equal [ 1, 0, 0, 1 ], first.values_at(:rows_added, :rows_removed, :rows_changed, :row_count)

    second.reload
    assert_equal "1 added, 0 removed, 0 changed (2 rows, was 1). Columns added: Domains.", second.diff_summary
    assert_match(/\AColumns added: Domains\n\+ 2: Two\n/, File.read(second.diff_path))
    assert_equal [ 1, 0, 0, 2 ], second.values_at(:rows_added, :rows_removed, :rows_changed, :row_count)
  end

  test "rewrites project build diffs the same way" do
    project = projects(:cwm)
    project.project_builds.destroy_all
    builds = [ "Identifier,Name\n1,One\n", "Identifier,Name\n1,One renamed\n" ].each_with_index.map do |csv, i|
      dir = @dir + "build-#{i}"
      dir.mkpath
      File.write(dir + "unified.csv", csv)
      File.write(dir + "diff.txt", "old format\n")
      project.project_builds.create!(status: :succeeded, archive_path: dir.to_s, diff_summary: "old", created_at: Time.current + i)
    end

    assert_equal 2, RewriteDiffs.builds(project)

    assert_equal "First download: 1 rows.", builds.first.reload.diff_summary
    last = builds.last.reload
    assert_equal "0 added, 0 removed, 1 changed (1 rows, was 1).", last.diff_summary
    assert_match(/~ 1 \(One renamed\): Name/, File.read(last.diff_path))
    assert_equal [ 0, 0, 1 ], last.values_at(:rows_added, :rows_removed, :rows_changed)
  end
end
