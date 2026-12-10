# frozen_string_literal: true

require_relative "judge_ledger"

module Sandi
  # Writes each completed Jev batch's nouls into the judgment cache.
  class BatchStore
    def initialize(judgments:, key_for:)
      @judgments, @key_for = judgments, key_for
    end

    def record(batch)
      batch.group.each { |judgment| judgments.record(key: key_for.call(judgment), noul: batch.answer.nouls.fetch(judgment.name)) }
    end

    private

    attr_reader :judgments, :key_for
  end

  # Wraps a set of concurrent thread outcomes to separate recorded batches from errors.
  class Outcomes
    def initialize(list) = @list = list

    def batches = list.filter_map(&:batch)
    def first_error = list.filter_map(&:error).first
    def failed? = !first_error.nil?
    def record_to(sinks) = batches.each { |batch| sinks.each { |sink| sink.record(batch) } }
    def raise_if_failed = (raise first_error if failed?)

    private

    attr_reader :list
  end

  # Answers each judgment from the record when it can, or else from Jev, recording what Jev says so that the same tree
  # is judged the same way next time.
  class Judge
    AT_ONCE = 8
    Batch = Data.define(:group, :answer)
    Outcome = Data.define(:batch, :error)

    def initialize(jev:, judgments:, ledger: JudgeLedger.new(description: jev.description, price: jev.price))
      @jev, @judgments, @ledger = jev, judgments, ledger
      @sinks = [build_store, ledger]
    end

    def description = jev.description
    def asked? = ledger.asked?
    def able?(judgments_list) = jev.ready? || unrecorded(judgments_list).empty?
    def report(judgments_list) = ledger.report(judgments_list.size)
    def spent = ledger.spent

    # Syncs any unrecorded answers from Jev into the cache file.
    def sync(judgments_list)
      fetch(judgments_list)
      save(judgments_list)
    rescue Error
      save_quietly(judgments_list)
      raise
    end

    # Recorded nouls for each judgment.
    def answers(judgments_list) = judgments_list.to_h { |judgment| [judgment, judgments.noul(key(judgment))] }

    def excuse(judgments_list)
      "#{unrecorded(judgments_list).size} of #{judgments_list.size} questions have no recorded answer and #{jev.unready}"
    end

    private

    attr_reader :jev, :judgments, :ledger, :sinks

    def build_store = BatchStore.new(judgments: judgments, key_for: method(:key))
    def build_outcomes(list) = Outcomes.new(list)
    def fetch(judgments_list) = ledger.timed { fetch_slices(judgments_list) }
    def fetch_slices(judgments_list) = missing_slices(judgments_list).each { |states| ask(states) }
    def save(judgments_list) = judgments.save(judgments_list.map { |judgment| key(judgment) })
    def missing_slices(judgments_list) = unrecorded(judgments_list).group_by(&:state).each_slice(AT_ONCE)
    def unrecorded(judgments_list) = judgments_list.reject { |judgment| judgments.noul(key(judgment)) }
    def key(judgment) = keys[judgment] ||= judgment.key(jev.model)
    def keys = @keys ||= {}.compare_by_identity

    # Every request asked at once is waited for, and what Jev answered is recorded, before the first failure is raised.
    def ask(states)
      outcomes = build_outcomes(run_concurrent(states))
      outcomes.record_to(sinks)
      outcomes.raise_if_failed
    end

    def run_concurrent(states)
      states.map { |_state, group| build_thread { quietly { build_batch(group) } } }.map { |thread| settle(thread) }
    end

    def build_thread(&block) = Thread.new(&block)
    def build_batch(group) = Batch.new(group: group, answer: ask_about(group))

    def settle(thread)
      Outcome.new(batch: thread.value, error: nil)
    rescue Error => error
      Outcome.new(batch: nil, error: error)
    end

    def ask_about(group) = jev.nouls(state: group.first.state, questions: questions(group))
    def questions(group) = group.to_h { |judgment| [judgment.name, judgment.question] }

    # A failure to save during an asking failure is swallowed so it does not replace the asking failure.
    def save_quietly(judgments_list)
      save(judgments_list)
    rescue Error
      nil
    end

    # A thread's error reaches whoever waits for it, so it needn't be printed as well.
    def quietly
      Thread.current.report_on_exception = false
      yield
    end
  end
end
