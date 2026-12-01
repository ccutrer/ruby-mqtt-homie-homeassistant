# frozen_string_literal: true

RSpec.describe MQTT::Homie::HomeAssistant::Node do
  let(:mqtt) { MQTT::Client.new }
  let(:device) { MQTT::Homie::Device.new("device", "Device", mqtt:, clear_topics: false) }
  let(:node) { device.node("shade", "Shade", "cover") }

  before do
    allow(mqtt).to receive_messages(connect: nil, subscribe: nil, publish: nil)
  end

  it "maps control, position, and state properties to cover discovery topics" do
    node.property("control", "Control", :enum, format: "up,down", retained: false) { nil }
    position = node.property("position", "Position", :integer, format: 0..100) { nil }
    node.property("state", "State", :enum, format: "open,closed")
    node.hass_cover("control",
                    position_property: position,
                    state_property: "state",
                    payload_open: "up",
                    payload_close: "down")
    node.publish

    expect(mqtt).to have_received(:publish).with(
      "homeassistant/cover/device/shade/config",
      a_string_including("homie/device/shade/control/set",
                         "homie/device/shade/position/set",
                         "homie/device/shade/state",
                         '"up"',
                         '"down"'),
      retain: true,
      qos: 1
    )
  end

  it "publishes a cover with a control property alone" do
    control = node.property("control", "Control", :enum, format: "up,down", retained: false) { nil }
    node.hass_cover(control)
    node.publish

    expect(mqtt).to have_received(:publish).with(
      "homeassistant/cover/device/shade/config",
      a_string_including("homie/device/shade/control/set"),
      retain: true,
      qos: 1
    )
  end

  it "publishes a cover with a position property alone" do
    position = node.property("position", "Position", :integer, format: 0..100) { nil }
    node.hass_cover(position_property: position)
    node.publish

    expect(mqtt).to have_received(:publish).with(
      "homeassistant/cover/device/shade/config",
      a_string_including('"homie/device/shade/position"', '"homie/device/shade/position/set"'),
      retain: true,
      qos: 1
    )
  end

  it "publishes a read-only cover with a state property alone" do
    state = node.property("state", "State", :enum, format: "open,closed")
    node.hass_cover(state_property: state)
    node.publish

    expect(mqtt).to have_received(:publish).with(
      "homeassistant/cover/device/shade/config",
      a_string_including('"homie/device/shade/state"'),
      retain: true,
      qos: 1
    )
  end

  it "publishes a read-only cover with a position property alone" do
    position = node.property("position", "Position", :integer, format: 0..100)
    node.hass_cover(position_property: position)
    node.publish

    expect(mqtt).to have_received(:publish).with(
      "homeassistant/cover/device/shade/config",
      a_string_matching(%r{\A(?!.*homie/device/shade/position/set).*"homie/device/shade/position"}),
      retain: true,
      qos: 1
    )
  end

  it "rejects a non-retained position property" do
    position = node.property("position", "Position", :integer, format: 0..100, retained: false) { nil }

    expect { node.hass_cover(position_property: position) }.to raise_error(
      ArgumentError, "Cover position property must be retained"
    )
  end

  it "requires a position topic when a set position topic is supplied" do
    expect { node.hass_cover(set_position_topic: "cover/position/set") }.to raise_error(
      ArgumentError, "set_position_topic requires position_topic"
    )
  end

  it "accepts a position range within reversed endpoints" do
    control = node.property("control", "Control", :enum, format: "up,down", retained: false) { nil }
    position = node.property("position", "Position", :float, format: 30.0..70.0)

    node.hass_cover(control, position_property: position, position_closed: 80, position_open: 20)
    node.publish

    expect(mqtt).to have_received(:publish).with(
      "homeassistant/cover/device/shade/config",
      a_string_including("homie/device/shade/position"),
      retain: true,
      qos: 1
    )
  end

  it "rejects a position range outside custom endpoints" do
    control = node.property("control", "Control", :enum, format: "up,down", retained: false) { nil }
    position = node.property("position", "Position", :integer, format: 0..100)

    expect do
      node.hass_cover(control, position_property: position, position_closed: 20, position_open: 80)
    end.to raise_error(ArgumentError, "Cover position property must be numeric with a range within 20..80")
  end

  [
    [:string, nil],
    [:integer, nil],
    [:integer, 1..101],
    [:float, -0.1..1.0]
  ].each do |datatype, format|
    it "rejects a #{datatype} position property with format #{format.inspect}" do
      control = node.property("control", "Control", :enum, format: "up,down", retained: false) { nil }
      position = node.property("position", "Position", datatype, format:)

      expect { node.hass_cover(control, position_property: position) }.to raise_error(
        ArgumentError, "Cover position property must be numeric with a range within 0..100"
      )
    end
  end
end
