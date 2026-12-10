# frozen_string_literal: true

require "json"
require "prism"
require_relative "errors"
require_relative "instructions"
require_relative "open_router"
require_relative "usage"

module Sandi
  # A code model, through OpenRouter, asked to rewrite a Ruby file so that what counts against it is gone. What it
  # answers is only a candidate: the caller keeps it if it checks out, so a bad rewrite costs a request and no more.
  class Rewriter
    # A reply with no Ruby in it. That is a bad try, not a failure to ask.
    Unusable = Class.new(StandardError)
    Brief = Data.define(:path, :source, :problems, :why)

    MODEL = "anthropic/claude-haiku-5.5"
    URL = "https://openrouter.ai/api/v1/chat/completions"
    # Room for a whole file, which is what the model gives back.
    MAX_TOKENS = 32_000
    CODE = /```(?:ruby)?\n(.*)```/m

    attr_reader :model

    # The model is told `instructions`. SANDI_AUTOCORRECT_URL sends the requests somewhere else, such as the fake model.
    def initialize(model = MODEL, instructions: "", router: nil, env: ENV)
      @model, @instructions = model, instructions
      @router = router || default_router(env)
      @usage_log = build_usage_log
    end

    def description = "#{model} through OpenRouter"
    def ready? = router.ready?
    def unready = router.unready
    def asked? = usage_log.asked?
    def report = usage_log.report

    # Requests a rewrite from the model and records its token and cost usage.
    def request_rewrite(brief)
      self.last_reply = fetch_reply(brief)
      usage_log.record(last_reply["usage"])
    rescue JSON::ParserError, TypeError, Net::HTTPBadResponse => error
      raise Error, "#{description} answered in a way sandi can't read: #{error.message}"
    end

    # The validated Ruby source extracted from the last reply.
    def last_code = extract_code(last_reply)

    private

    attr_reader :instructions, :router, :usage_log
    attr_accessor :last_reply

    def build_usage_log = UsageLog.new(description: description)

    def default_router(env)
      OpenRouter.new(url: env.fetch("SANDI_AUTOCORRECT_URL", URL), who: description, read_timeout: 300, env: env)
    end

    def fetch_reply(brief)
      reply = JSON.parse(router.post(JSON.generate(request(brief))))
      reply.is_a?(Hash) ? reply : raise(TypeError, "the reply is not a JSON object")
    end

    def request(brief)
      system = {"role" => "system", "content" => instructions}
      user = {"role" => "user", "content" => prompt(brief)}
      {"model" => model, "max_tokens" => MAX_TOKENS, "usage" => {"include" => true}, "messages" => [system, user]}
    end

    def prompt(brief)
      rejected = "Your last rewrite was rejected: #{brief.why}\nTry again from the file as it is below.\n\n" if brief.why
      listing = brief.problems.map { |problem| "- #{problem}" }.join("\n")
      "#{rejected}File: #{brief.path}\n\nWhat is wrong with it:\n#{listing}\n\n```ruby\n#{brief.source}```"
    end

    def extract_code(reply)
      choice = Array(reply["choices"]).first
      code = choice.is_a?(Hash) ? choice.dig("message", "content").to_s[CODE, 1] : nil
      raise Unusable, "the reply had no Ruby code block" unless code
      raise Unusable, "the reply was not valid Ruby" unless Prism.parse(code).success?
      code
    end
  end
end
