# frozen_string_literal: true

require_relative "extension"

module SidekiqWebGoogleAuth
  class Builder < Rack::Builder
    def initialize(app, **, &)
      @app = app
      super
    end

    def call(env)
      accept?(env) ? admit(env) : deny(env)
    end

    private

    def accept?(env)
      return true if env["PATH_INFO"].start_with?("/auth")
      session(env)[:authenticated]
    end

    def admit(env)
      @app.call(env)
    end

    def deny(env)
      if navigation?(env)
        [302, { "location" => "#{env["SCRIPT_NAME"]}/auth/oauth" }, ["Found"]]
      else
        [401, { "content-type" => "text/plain" }, ["Unauthorized"]]
      end
    end

    # Background requests (e.g. dashboard polling) must not start a sign-in: it overwrites the
    # OmniAuth state of a sign-in in progress.
    def navigation?(env)
      case env["HTTP_SEC_FETCH_MODE"]
      when "navigate" then env.fetch("HTTP_SEC_FETCH_DEST", "document") == "document"
      when nil then env["HTTP_ACCEPT"].to_s.include?("text/html")
      else false
      end
    end

    def session(env)
      env["rack.session"]
    end
  end
end
