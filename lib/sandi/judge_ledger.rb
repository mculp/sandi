# frozen_string_literal: true

module Sandi
  # Tracks how many Jev questions were asked, their input tokens, elapsed time, and formatted cost summaries.
  class JudgeLedger
    def initialize(description:, price:)
      @description, @price = description, price
      @asked, @tokens, @seconds = 0, 0, 0.0
    end

    def asked? = asked.positive?

    def record(batch)
      self.asked = asked + batch.group.size
      self.tokens = tokens + batch.answer.tokens
    end

    def timed
      start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      yield
      self.seconds = seconds + Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
    end

    def report(total)
      return "asked Jev nothing: all #{total} answers were recorded" if asked.zero?
      "asked #{description} #{asked} of #{total} questions #{took}"
    end

    def spent = "asked #{description} #{asked} question#{"s" unless asked == 1} #{took}"

    private

    attr_reader :description, :price
    attr_accessor :asked, :tokens, :seconds

    def took = format("in %.1fs: %d input tokens, about $%.5f", seconds, tokens, tokens * price)
  end
end
