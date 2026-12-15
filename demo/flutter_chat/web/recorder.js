// Forward one mono channel. The output stays silent to avoid mic feedback.
class Recorder extends AudioWorkletProcessor {
  process(inputs) {
    const samples = inputs[0]?.[0];
    if (samples) this.port.postMessage(samples);
    return true;
  }
}
registerProcessor('recorder', Recorder);
