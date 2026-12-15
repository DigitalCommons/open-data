class DataSourceRunJob < ApplicationJob
  queue_as :default

  # Run one source at a time. Most converters share one geocode cache
  # directory (../caches/filecache) and se-open-data's FileCache rewrites the
  # whole directory on save, so a run that loads it while another saves reads
  # a partial cache, geocodes again and saves that partial set. A single key
  # also covers two runs of one source enqueued in the same instant, which
  # the check-then-act running? tests in the controllers and
  # ScheduleDispatchJob allow.
  # (Solid Queue only; the semaphore expires after `duration` as a leak guard.)
  limits_concurrency key: "all-sources", duration: 4.hours

  def perform(download_run)
    DataSourceRunner.new(download_run).call
  end
end
