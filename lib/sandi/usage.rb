# frozen_string_literal: true

module Sandi
  # Accumulates token counts and cost across OpenRouter chat completion replies.
  class Usage
    def initialize(raw = {}) = @raw = raw.is_a?(Hash) ? raw : {}

    def prompt_tokens = raw["prompt_tokens"].to_i
    def completion_tokens = raw["completion_tokens"].to_i
    def cost = raw["cost"].to_f + upstream_cost

    private

    attr_reader :raw

    def upstream_cost = raw["is_byok"] ? raw.dig("cost_details", "upstream_inference_cost").to_f : 0.0
  end

  # Tracks request count, tokens, and cost across rewriter calls.
  class UsageLog
    def initialize(description:)
      @description = description
      @requests, @tokens_in, @tokens_out, @cost = 0, 0, 0, 0.0
    end

    def asked? = requests.positive?

    def record(raw_usage)
      usage = build_usage(raw_usage)
      self.requests = requests + 1
      self.tokens_in = tokens_in + usage.prompt_tokens
      self.tokens_out = tokens_out + usage.completion_tokens
      self.cost = cost + usage.cost
    end

    def report
      format("asked %s %d request%s: %d input tokens, %d output tokens, about $%.4f",
             description, requests, ("s" unless requests == 1), tokens_in, tokens_out, cost)
    end

    private

    attr_reader :description
    attr_accessor :requests, :tokens_in, :tokens_out, :cost

    def build_usage(raw_usage) = Usage.new(raw_usage)
  end
end
