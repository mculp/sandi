# frozen_string_literal: true

require "json"
require "open3"
require_relative "errors"

module Sandi
  # RuboCop run over what the project's .rubocop.yml includes. The one place that knows it is a program on the PATH, which
  # under `bundle exec` is the project's own.
  class Rubocop
    # The version sandi is tested against. A baseline's counts are one version's, so a project pins RuboCop where it
    # pins its other gems, and the baseline records which version it was.
    VERSION = "1.87.0"
    INSTALL = "add rubocop to the Gemfile, or gem install rubocop -v #{VERSION} --no-document"
    Result = Data.define(:out, :err, :status)

    def initialize(root, command: "rubocop", runner: Open3)
      @root, @command, @runner = root, command, runner
    end

    # RuboCop's JSON report. It exits 1 when it finds offenses, which is what this exists to count.
    def report = parse(capture)

    private

    attr_reader :root, :command, :runner

    def capture
      Result.new(*runner.capture3(command, "--format", "json", "--cache", "false", chdir: root))
    rescue Errno::ENOENT
      raise Error, "rubocop is not installed. Install it with: #{INSTALL}"
    end

    def parse(result)
      return JSON.parse(result.out) if [0, 1].include?(result.status.exitstatus)
      raise Error, "rubocop exited #{result.status.exitstatus}: #{result.err.strip}"
    end
  end
end
