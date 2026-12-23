require "rails_helper"

RSpec.describe Bookings::Creator do
  let(:customer) { create(:user, role: :customer) }
  let(:provider) { create(:provider_profile) }
  let(:service)  { create(:service, provider_profile: provider, duration_minutes: 60, instant_booking: true, requires_approval: false) }
  let(:start_at) do
    t = Time.current.next_week.change(hour: 10, min: 0)
    t += 1.day until (1..5).include?(t.wday)
    t
  end

  it "creates a confirmed booking for instant-booking services" do
    result = described_class.new(customer: customer, service: service, start_time: start_at, timezone: "UTC").call
    expect(result).to be_success
    expect(result.booking).to be_confirmed
  end

  it "prevents overlapping bookings" do
    described_class.new(customer: customer, service: service, start_time: start_at, timezone: "UTC").call
    result2 = described_class.new(customer: create(:user), service: service, start_time: start_at + 30.minutes, timezone: "UTC").call
    expect(result2).not_to be_success
    expect(result2.errors.join).to match(/overlap|availability/i)
  end

  # Two requests can both pass the availability check before either one saves.
  # Skipping the check for both recreates that, leaving only the database rule.
  it "is refused by the database when two requests both pass the availability check" do
    allow_any_instance_of(Availability::Checker).to receive(:available?).and_return(true)

    first  = described_class.new(customer: customer, service: service, start_time: start_at, timezone: "UTC").call
    second = described_class.new(customer: create(:user), service: service, start_time: start_at + 30.minutes, timezone: "UTC").call

    expect(first).to be_success
    expect(second).not_to be_success
    expect(second.errors.join).to include("overlaps with an existing booking")
    expect(provider.bookings.count).to eq(1)
  end

  it "puts approval-required services into pending state" do
    approval = create(:service, provider_profile: provider, duration_minutes: 60, instant_booking: false, requires_approval: true)
    result = described_class.new(customer: customer, service: approval, start_time: start_at + 2.hours, timezone: "UTC").call
    expect(result.booking).to be_pending
  end
end
