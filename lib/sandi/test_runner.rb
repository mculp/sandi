# frozen_string_literal: true

require "open3"

module Sandi
  # Runs a project's test command in a shell and reports the tail of failing output.
  class TestRunner
    TAIL = 40
    TestRun = Data.define(:output, :success)

    def initialize(root:, command:)
      @root, @command = root, command
    end

    def failure = format_failure(execute)

    private

    attr_reader :root, :command

    def execute
      output, status = Open3.capture2e("/bin/sh", "-c", command, chdir: root)
      TestRun.new(output, status.success?)
    end

    def format_failure(run)
      "the tests failed:\n#{run.output.lines.last(TAIL).join}" unless run.success
    end
  end
end
