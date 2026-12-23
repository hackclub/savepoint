require "test_helper"
require_relative "../../support/admin_mcp_helpers"

# /admin/stats.json: aggregates for the external stats page. Admins only, never cached, no person in it.
class Admin::StatsControllerTest < ActionDispatch::IntegrationTest
  include AdminMcpHelpers

  setup do
    @admins = Rails.configuration.x.admin_slack_ids
    create_insights_views
    Rails.configuration.x.admin_slack_ids = [ "U0ORPHEUS" ]
  end

  teardown { Rails.configuration.x.admin_slack_ids = @admins }

  test "a non-admin gets the same 404 as an unknown path" do
    get "/admin/stats.json"
    assert_response :not_found

    sign_in_as(users(:ana))
    get "/admin/stats.json"
    assert_response :not_found
  end

  test "admins get the queues, daily active people and approved projects" do
    projects(:ana).create_extension!(reason: "exams")
    sign_in_as(users(:orpheus))
    get "/admin/stats.json"

    assert_response :success
    assert_equal "no-store", response.headers["Cache-Control"]
    json = JSON.parse(response.body)
    assert_equal "savepoint", json["program"]
    assert_equal %w[extensions orders ships], json["queues"].keys.sort
    assert_equal %w[count oldest_at], json["queues"]["extensions"].keys.sort
    assert_equal 1, json["queues"]["extensions"]["count"]
    assert_equal Order.waiting.count, json["queues"]["orders"]["count"]
    assert_equal Ship.pending.count, json["queues"]["ships"]["count"]
    assert_nil json["queues"]["ships"]["oldest_at"] if Ship.pending.none?

    days = json["daily_active_users"].map { |row| row["date"] }
    assert_equal StatsJson::DAYS, days.size
    assert_equal days.sort, days
    assert_equal %w[count date], json["daily_active_users"].first.keys.sort
    assert_equal Project.where(user_id: User.participants.select(:id)).joins(:ships).merge(Ship.approved).distinct.count, json["weighted_projects"]["total"]
    assert_equal json["weighted_projects"]["total"], json["weighted_projects"]["by_day"].sum { |row| row["count"] }
  end

  test "each approved project counts once, on the Eastern day of its first approval" do
    travel_to Time.utc(2026, 10, 24, 20)
    project = projects(:ana)
    2.times do |i|
      project.ships.create!(title: "Beat Sheet", description: "A rhythm game where every beat is a cell lighting up in time.",
                            repo_url: "https://example.com/repo", demo_url: "https://example.com/demo", hours: 3, status: "approved", approved_hours: 3,
                            review_hours: 3, decided_at: Time.utc(2026, 10, 23 + i, 3),
                            screenshot: Rack::Test::UploadedFile.new(file_fixture("screenshot.png"), "image/png"), screenshot_shows_game: true)
    end
    sign_in_as(users(:orpheus))
    get "/admin/stats.json"

    assert_equal({ "total" => 1, "by_day" => [ { "date" => "2026-10-22", "count" => 1 } ] }, JSON.parse(response.body)["weighted_projects"])
  end

  private
    def sign_in_as(user)
      mock_hack_club_auth(uid: user.hca_id, slack_id: user.slack_id, email: user.email, name: user.name, first_name: user.first_name)
      post "/auth/hackclub"
      follow_redirect!
    end
end
