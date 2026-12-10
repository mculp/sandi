# frozen_string_literal: true

require_relative "fake_server"

# Jev on localhost, answering the way Jev does through OpenRouter: a noul for each question, by the question's name,
# from the block the test gives.
class FakeJev < FakeServer
  PATH = "/api/v1/systemone"

  def asked_states = requests.map { |request| request.body["state"] }
  def asked_comments = asked_states.map { |state| state["comment"] }
  def asked_codes = asked_states.map { |state| state["code"] }
  def first_questions = requests.first.body["questions"]
  def last_state = asked_states.last

  private

  # Every field Jev sends back: the answers by question name, the model that gave them and the tokens it read.
  def made_up(body)
    {"model" => "jev-1.14.0", "answers" => answers_for(body), "usage" => {"input_tokens" => 120, "output_tokens" => 12}}
  end

  def answers_for(body)
    body["questions"].keys.to_h { |name| [name, {"type" => "noul", "noul" => handler.call(body["state"], name)}] }
  end
end
