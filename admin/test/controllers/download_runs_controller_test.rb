require "test_helper"

class DownloadRunsControllerTest < ActionDispatch::IntegrationTest
  include OpenDataTestHelper

  setup do
    setup_open_data_env
    sign_in_as(users(:settled))
    @run = download_runs(:alpha_success)
  end

  teardown { teardown_open_data_env }

  test "requires authentication" do
    sign_out
    get download_run_path(@run)
    assert_redirected_to new_session_path
  end

  test "show renders log and diff summary" do
    get download_run_path(@run)
    assert_response :success
    assert_select "h1", "Run ##{@run.id}"
    assert_select ".crumb a[href=?]", data_source_path(@run.data_source)
    assert_select "p", /2 added, 1 removed, 3 changed/
  end

  test "show flags refused geocoding requests" do
    @run.update!(geocode_warnings: 3)
    get download_run_path(@run)
    assert_select ".pill.bad", "3 geocoding warnings. The geocoder was refused; see the log."

    @run.update!(geocode_warnings: 0)
    get download_run_path(@run)
    assert_select ".pill.bad", { count: 0, text: /geocoding/ }
  end

  test "show offers to delete the run behind a confirmation" do
    get download_run_path(@run)
    assert_select "form[action=?][method=post]", download_run_path(@run) do
      assert_select "input[name=_method][value=delete]"
      assert_select "button", "Delete run"
    end
    assert_select "form[data-turbo-confirm*=?]", "Delete this run?"
  end

  test "destroy removes the run with its archive and uploaded file" do
    source = data_sources(:alpha)
    run = archive_standard_csv(source, "Identifier,Name\n1,One\n")
    incoming = OpenData.downloads_root + source.directory + "incoming"
    FileUtils.mkdir_p(incoming)
    upload = incoming + "2026-12-01_120000-data.csv"
    File.write(upload, "Identifier,Name\n1,One\n")
    run.update!(triggered_by: :upload, uploaded_file_path: upload.to_s, uploaded_filename: "data.csv")
    archive = run.archive_path

    delete download_run_path(run)
    assert_redirected_to data_source_path(source)
    assert_equal "Run deleted.", flash[:notice]
    assert_not DownloadRun.exists?(run.id)
    assert_not Dir.exist?(archive)
    assert_not File.exist?(upload)
  end

  test "destroy refuses a run that is in progress" do
    @run.update!(status: :running)
    delete download_run_path(@run)
    assert_redirected_to download_run_path(@run)
    assert_equal "A run in progress cannot be deleted.", flash[:alert]
    assert DownloadRun.exists?(@run.id)
  end

  test "standard_csv and diff redirect when not archived" do
    get standard_csv_download_run_path(@run)
    assert_redirected_to download_run_path(@run)

    get diff_download_run_path(@run)
    assert_redirected_to download_run_path(@run)
  end

  test "standard_csv and diff download archived files" do
    dir = OpenData.downloads_root + "alpha/2026-01-01_000000"
    FileUtils.mkdir_p(dir)
    File.write(dir + "standard.csv", default_csv)
    File.write(dir + "diff.txt", "+ 1: One\n")
    @run.update!(archive_path: dir.to_s, started_at: Time.utc(2026, 10, 5, 6, 0, 12))

    get standard_csv_download_run_path(@run)
    assert_response :success
    assert_equal default_csv, response.body
    assert_match(/filename="20261005-060012-alpha-standard\.csv"/, response.headers["Content-Disposition"])

    get diff_download_run_path(@run)
    assert_response :success
    assert_equal "+ 1: One\n", response.body
    assert_match(/filename="20261005-060012-alpha-diff\.txt"/, response.headers["Content-Disposition"])
  end
end
