# The numbers the external stats page reads: JSON only, aggregates only (StatsJson). Admins only, like every admin page.
class Admin::StatsController < Admin::BaseController
  def show
    response.headers["Cache-Control"] = "no-store"
    render json: StatsJson.new.as_json
  end
end
