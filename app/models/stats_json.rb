# The numbers the external stats page reads, from GET /admin/stats.json (admins only, like every /admin page). Aggregates only:
# counts and dates, never a person. It reshapes what /admin already works out (the waiting tiles, AdminSummary's daily DAU) so
# the two never disagree.
class StatsJson
  DAYS = 28
  ZONE = "America/New_York"

  def initialize(today: Time.current.in_time_zone(ZONE).to_date, now: Time.current)
    @today = today
    @now = now
  end

  def as_json(*)
    {
      program: "savepoint", generated_at: @now.iso8601,
      queues: { orders: queue(Order.waiting), ships: queue(Ship.pending), extensions: queue(Extension.pending) },
      daily_active_users:, weighted_projects:
    }
  end

  private
    # The three "waiting" tiles of the admin home: orders waiting, ships in review or awaiting their fraud check, extensions pending.
    def queue(scope)
      count, oldest = scope.pick(Arel.star.count, scope.arel_table[:created_at].minimum)
      { count:, oldest_at: oldest&.iso8601 }
    end

    # The admin home's DAU (AdminSummary): finished days of the program plus today as far as it's got, on Eastern days, oldest
    # first. A day outside the program (or before Hackatime time counted) has no builders: 0.
    def daily_active_users
      summary = AdminSummary.cached
      by_date = summary[:daily].to_h { |row| [ row[:date], row[:dau] ] }
      by_date[summary[:today_row][:date]] = summary[:today_row][:dau] if summary[:today_row]
      ((@today - (DAYS - 1))..@today).map { |date| { date: date.iso8601, count: by_date.fetch(date, 0) } }
    end

    # Save Point has no project weighting (hours are approved per ship, approved_hours), so a weighted project is the program's
    # own notion of an approved one: a project with an approved ship (a participant's; admins and test accounts left out, as on
    # /admin), counted once, on the Eastern day its first approval was decided.
    def weighted_projects
      mine = Project.where(user_id: User.participants.select(:id)).select(:id)
      firsts = Ship.approved.where(project_id: mine).group(:project_id).minimum(:decided_at)
      counts = firsts.values.compact.map { |at| at.in_time_zone(ZONE).to_date }.tally
      { total: firsts.size, by_day: counts.sort.map { |date, count| { date: date.iso8601, count: } } }
    end
end
