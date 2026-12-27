interface TickInput {
    movement: number;
    positionMm: number;
    contact: number;
    steps: number;
    hits: number;
}

interface TickOutput {
    movement: number;
    observedPositionMm: number;
    steps: number;
    hits: number;
    contactAck: number;
}

type Exchange = () => boolean;

(() => {
    function onTick(input: Readonly<TickInput>, output: TickOutput): void {
        output.movement = input.movement;
        output.observedPositionMm = input.positionMm;
        output.steps = input.steps + 1;
        output.hits = input.hits + input.contact;
        output.contactAck = input.contact;
    }

    // Wasm adapter. The interpreter evaluates this script to obtain the factory.
    return function bindExchange(record: ArrayBuffer): Exchange {
        const words = new Uint32Array(record);
        const input: TickInput = { movement: 0, positionMm: 0, contact: 0, steps: 0, hits: 0 };
        const output: TickOutput = { movement: 0, observedPositionMm: 0, steps: 0, hits: 0, contactAck: 0 };

        return function exchange(): boolean {
            const caps = words[5];
            const positionMm = words[6] | 0;
            const movement = words[7] | 0;
            const contact = words[8], steps = words[9], hits = words[10];

            if (words[0] !== 48 || words[1] !== 2 ||
                !words[2] || !words[3] || !words[4] || words[11] !== 0 ||
                caps > 7 || positionMm < -9000 || positionMm > 9000 ||
                movement < -1 || movement > 1 ||
                contact > 1 || hits > steps || steps === 0xffffffff ||
                (!(caps & 1) && movement !== 0) ||
                (!(caps & 2) && positionMm !== 0) ||
                (!(caps & 4) && contact !== 0)) return false;

            input.movement = movement;
            input.positionMm = positionMm;
            input.contact = contact;
            input.steps = steps;
            input.hits = hits;
            onTick(input, output);

            // The first six words and reserved word already match the reply.
            words[6] = output.movement;
            words[7] = output.observedPositionMm;
            words[8] = output.steps;
            words[9] = output.hits;
            words[10] = output.contactAck;
            return true;
        };
    };
})();
