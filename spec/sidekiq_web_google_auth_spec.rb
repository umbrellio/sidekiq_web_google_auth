# frozen_string_literal: true

require "sidekiq/web"
require "rack/test"
require "rack/session"

RSpec.describe SidekiqWebGoogleAuth do
  include Rack::Test::Methods

  def reset!
    cfg = Sidekiq::Config.new
    cfg[:backtrace_cleaner] = Sidekiq::Config::DEFAULTS[:backtrace_cleaner]
    cfg.logger = Logger.new(IO::NULL)
    cfg.logger.level = Logger::WARN
    Sidekiq.instance_variable_set :@config, cfg
    cfg
  end

  def app
    @app ||= Rack::Lint.new(Sidekiq::Web.new)
  end

  def perform_oauth!
    get("/", {}, { "HTTP_SEC_FETCH_MODE" => "navigate", "HTTP_SEC_FETCH_DEST" => "document" })
    expect(last_response.status).to eq(302)
    expect(last_response.headers["Location"]).to eq(omniauth_url)

    follow_redirect!
    expect(last_response.status).to eq(302)
    expect(last_response.headers["Location"]).to eq("http://example.org#{callback_url}")

    follow_redirect!
  end

  before do
    @config = reset!

    Sidekiq::Web.configure do |c|
      c.middlewares.clear

      secrets = "35c5108120cb479eecb4e947e423cad6da6f38327cf0ebb323e30816d74fa01f"
      c.use(Rack::Session::Cookie, secrets:)
    end

    described_class.setup!(
      client_id: "test_client_id", client_secret: "test_client_secret",
      authorized_emails:, authorized_emails_domains:, **provider_options
    )
  end

  let(:auth_page_url) { "/auth/page" }
  let(:omniauth_url) { "/auth/oauth" }
  let(:callback_url) { "/auth/oauth/callback" }
  let(:callback_email) { "test@mail.com" }
  let(:authorized_emails) { %w[test@mail.com] }
  let(:authorized_emails_domains) { %w[mail.com] }
  let(:provider_options) { {} }

  before { OmniAuth.config.add_mock(:oauth, info: { email: callback_email }) }

  after { OmniAuth.config.mock_auth[:oauth] = nil }

  shared_examples "authenticates user" do
    specify do
      perform_oauth!
      expect(last_response.status).to eq(302)
      expect(last_response.headers["Location"]).to eq("http://example.org/")
      expect(last_request.env.dig("rack.session", "authenticated")).to be_truthy
    end
  end

  shared_examples "doesn't authenticate user" do
    specify do
      perform_oauth!
      expect(last_response.status).to eq(302)
      expect(last_response.headers["Location"]).to eq("http://example.org#{auth_page_url}")
      expect(last_request.env.dig("rack.session", "authenticated")).to be_falsey

      follow_redirect!
      expect(last_response.status).to eq(200)
      expect(last_response.body).to include(
        "Access denied",
        "<a href='#{omniauth_url}?prompt=select_account'>Sign in with another Google account</a>",
      )
    end
  end

  context "when starting Google authorization" do
    around do |example|
      original_test_mode = OmniAuth.config.test_mode
      OmniAuth.config.test_mode = false
      example.run
    ensure
      OmniAuth.config.test_mode = original_test_mode
    end

    let(:authorize_url) { URI.parse(last_response.headers.fetch("Location")) }
    let(:authorize_params) { Rack::Utils.parse_query(authorize_url.query) }

    before { get(omniauth_url) }

    it "redirects to Google with the account picker enabled" do
      expect(last_response.status).to eq(302)
      expect(authorize_url.host).to eq("accounts.google.com")
      expect(authorize_params).to include("prompt" => "select_account")
    end

    context "with custom provider options" do
      let(:provider_options) { { prompt: "consent", hd: "example.com", name: "custom" } }

      it "passes provider options to Google and keeps the OAuth route names" do
        expect(authorize_params).to include(
          "prompt" => "consent",
          "hd" => "example.com",
          "redirect_uri" => "http://example.org#{callback_url}",
        )
      end
    end

    context "with a nil prompt" do
      let(:provider_options) { { prompt: nil } }

      it "omits the prompt from the authorization URL" do
        expect(authorize_params).not_to have_key("prompt")
      end

      it "honours the prompt request parameter" do
        get("#{omniauth_url}?prompt=select_account")

        expect(authorize_url.host).to eq("accounts.google.com")
        expect(authorize_params).to include("prompt" => "select_account")
      end
    end
  end

  context "with an unauthenticated request" do
    it "redirects an older browser's page load that sends no Sec-Fetch-Mode" do
      get("/", {}, { "HTTP_ACCEPT" => "text/html,application/xhtml+xml;q=0.9,*/*;q=0.8" })

      expect(last_response.status).to eq(302)
      expect(last_response.headers["Location"]).to eq(omniauth_url)
    end

    it "answers a background fetch with 401 and starts no sign-in" do
      get("/stats", {}, { "HTTP_SEC_FETCH_MODE" => "cors", "HTTP_ACCEPT" => "application/json" })

      expect(last_response.status).to eq(401)
      expect(last_response.headers["content-type"]).to eq("text/plain")
      expect(last_response.body).to eq("Unauthorized")
    end

    it "answers a frame navigation with 401" do
      get("/", {}, { "HTTP_SEC_FETCH_MODE" => "navigate", "HTTP_SEC_FETCH_DEST" => "iframe" })

      expect(last_response.status).to eq(401)
    end

    context "with a sign-in in progress" do
      around do |example|
        original_test_mode = OmniAuth.config.test_mode
        OmniAuth.config.test_mode = false
        example.run
      ensure
        OmniAuth.config.test_mode = original_test_mode
      end

      it "keeps its state when a background fetch is denied" do
        get(omniauth_url, {}, { "HTTP_SEC_FETCH_MODE" => "navigate" })
        state = last_request.env["rack.session"]["omniauth.state"]
        expect(state).to be_a(String)

        get("/stats", {}, { "HTTP_SEC_FETCH_MODE" => "cors", "HTTP_ACCEPT" => "application/json" })

        expect(last_response.status).to eq(401)
        expect(last_request.env["rack.session"]["omniauth.state"]).to eq(state)
      end
    end

    it "answers a request with no Sec-Fetch-Mode and a non-HTML Accept with 401" do
      get("/stats", {}, { "HTTP_ACCEPT" => "*/*" })

      expect(last_response.status).to eq(401)
    end
  end

  it "shows a retry page after an OmniAuth failure" do
    OmniAuth.config.mock_auth[:oauth] = :invalid_credentials

    perform_oauth!
    expect(last_response.status).to eq(302)
    failure_url = URI.parse(last_response.headers.fetch("Location"))
    expect(failure_url.path).to eq("/auth/failure")
    failure_params = Rack::Utils.parse_query(failure_url.query)
    expect(failure_params).to include("message" => "invalid_credentials")

    follow_redirect!
    expect(last_response.status).to eq(200)
    expect(last_response.body).to include(
      "Google sign-in failed", "invalid_credentials", "<a href='#{omniauth_url}'>Try again</a>"
    )
  end

  it "shows an OmniAuth error key on the failure page" do
    get("/auth/failure", message: "csrf_detected")

    expect(last_response.status).to eq(200)
    expect(last_response.body).to include("Google sign-in failed. csrf_detected")
  end

  it "does not show arbitrary text on the failure page" do
    get("/auth/failure", message: "Call 555 now")

    expect(last_response.status).to eq(200)
    expect(last_response.body).to include("Google sign-in failed.")
    expect(last_response.body).not_to include("555")
  end

  it "denies a callback without OAuth credentials" do
    allow(OmniAuth).to receive(:mock_auth_for).with("oauth").and_return(nil)

    perform_oauth!

    expect(last_response.status).to eq(302)
    expect(last_response.headers["Location"]).to eq("http://example.org#{auth_page_url}")
  end

  context "with only authorized_emails" do
    let(:authorized_emails_domains) { [] }

    it_behaves_like "authenticates user"

    context "non-listed email in callback" do
      let(:callback_email) { "wrong@example.com" }

      it_behaves_like "doesn't authenticate user"
    end
  end

  context "with only authorized_emails_domains" do
    let(:authorized_emails) { [] }

    it_behaves_like "authenticates user"

    context "non-listed email domain" do
      let(:callback_email) { "test@example.com" }

      it_behaves_like "doesn't authenticate user"
    end
  end

  context "with both authorized_emails and authorized_emails_domains" do
    let(:authorized_emails) { %w[test@mail.com] }
    let(:authorized_emails_domains) { %w[mail.com] }

    it_behaves_like "authenticates user"

    context "non-listed email" do
      let(:authorized_emails) { %w[other@mail.com] }

      it_behaves_like "doesn't authenticate user"
    end

    context "non-listed email domain" do
      let(:authorized_emails_domains) { %w[example.com] }

      it_behaves_like "doesn't authenticate user"
    end
  end

  context "logging out" do
    it "clears user session and redirects to the signed-out page" do
      perform_oauth!
      expect(last_request.env.dig("rack.session", "authenticated")).to be_truthy
      get("/logout")
      expect(last_response.status).to eq(302)
      expect(last_response.headers["Location"]).to eq("http://example.org/auth/signed_out")
      expect(last_request.env.dig("rack.session", "authenticated")).to be_falsey

      follow_redirect!
      expect(last_response.status).to eq(200)
      expect(last_response.body).to include(
        "signed out", "<a href='#{omniauth_url}?prompt=select_account'>Sign in again</a>"
      )
    end
  end
end
