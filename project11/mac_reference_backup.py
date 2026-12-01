import random
from dataclasses import dataclass

SHIFT = 2
NUM_OPERATIONS = 1000
RANDOM_SEED = 621
LFSR_INITIAL = 0xACE1


@dataclass
class MACState:
    accumulator: int = 0
    residual: int = 0
    saturated: bool = False


def signed_limits(width):
    return -(1 << (width - 1)), (1 << (width - 1)) - 1


def saturate(value, width):
    low, high = signed_limits(width)
    return max(low, min(high, value))


def lfsr_next(state):
    feedback = (
        ((state >> 15) ^ (state >> 13) ^
         (state >> 12) ^ (state >> 10)) & 1
    )
    return ((state << 1) & 0xFFFF) | feedback


def quantize(value, mode, shift, random_threshold):
    scale = 1 << shift
    magnitude = abs(value)

    quotient, remainder = divmod(magnitude, scale)

    if mode == 0:
        rounded = quotient

    elif mode == 1:
        rounded = quotient + int(remainder * 2 >= scale)

    elif mode == 2:
        rounded = quotient + int(random_threshold < remainder)

    else:
        raise ValueError("Invalid rounding mode")

    result = rounded * scale

    if value < 0:
        result = -result

    residual = value - result

    return result, residual


def generate_operations(count, seed):
    rng = random.Random(seed)

    return [
        (rng.randint(-8, 7), rng.randint(-8, 7))
        for _ in range(count)
    ]


def calculate_metrics(errors):
    if not errors:
        return 0.0, 0.0, 0

    bias = sum(errors) / len(errors)

    mse = sum(e * e for e in errors) / len(errors)

    maximum_error = max(abs(e) for e in errors)

    return bias, mse, maximum_error


def evaluate_configuration(
    operations,
    acc_width,
    residual_width,
    mode,
    shift,
):
    compensated = MACState()
    baseline = 0
    reference = 0

    compensated_errors = []
    baseline_errors = []

    lfsr = LFSR_INITIAL

    for a, b in operations:

        # Signed INT4 multiplication
        product = a * b

        # Same stochastic threshold for both MAC architectures
        random_threshold = lfsr & ((1 << shift) - 1)

        # Residual-compensated MAC
        corrected = product + compensated.residual

        quantized, next_residual = quantize(
            corrected, mode, shift, random_threshold
        )

        next_accumulator = compensated.accumulator + quantized

        low, high = signed_limits(acc_width)

        if next_accumulator > high or next_accumulator < low:
            compensated.saturated = True

        compensated.accumulator = saturate(
            next_accumulator, acc_width
        )

        compensated.residual = saturate(
            next_residual, residual_width
        )

        # Conventional MAC: no residual feedback
        baseline_quantized, _ = quantize(
            product, mode, shift, random_threshold
        )

        baseline = saturate(
            baseline + baseline_quantized,
            acc_width
        )

        # Full-precision reference accumulation
        reference = saturate(
            reference + product,
            acc_width
        )

        # Measure error AFTER EVERY operation
        compensated_errors.append(
            compensated.accumulator - reference
        )

        baseline_errors.append(
            baseline - reference
        )

        # Advance the same 16-bit LFSR used by the RTL
        lfsr = lfsr_next(lfsr)

    return {
        "compensated": calculate_metrics(compensated_errors),
        "baseline": calculate_metrics(baseline_errors),
        "compensated_state": compensated,
        "baseline_final": baseline,
        "reference_final": reference,
        "compensated_errors": compensated_errors,
        "baseline_errors": baseline_errors,
    }


def main():

    operations = generate_operations(
        NUM_OPERATIONS, RANDOM_SEED
    )

    modes = {
        0: "TRUNCATE",
        1: "NEAREST",
        2: "STOCHASTIC",
    }

    configurations = [
        (16, 4),
        (16, 8),
        (24, 4),
        (24, 8),
    ]

    print("=" * 70)
    print("PROJECT 11: RESIDUAL-COMPENSATED INT4 MAC")
    print("=" * 70)

    print("Operations:", NUM_OPERATIONS)
    print("Random seed:", RANDOM_SEED)
    print("Quantization shift:", SHIFT)

    for acc_width, residual_width in configurations:

        print("\n" + "-" * 70)
        print(
            f"ACC_WIDTH={acc_width}, "
            f"RES_WIDTH={residual_width}"
        )

        for mode, mode_name in modes.items():

            result = evaluate_configuration(
                operations,
                acc_width,
                residual_width,
                mode,
                SHIFT,
            )

            comp = result["compensated"]
            base = result["baseline"]

            print("\nRounding mode:", mode_name)

            print("Full-precision final result:",
                  result["reference_final"])

            print("Compensated final result:",
                  result["compensated_state"].accumulator)

            print("Baseline final result:",
                  result["baseline_final"])

            print("Final residual:",
                  result["compensated_state"].residual)

            print("\nRESIDUAL-COMPENSATED MAC")
            print("Bias:", comp[0])
            print("MSE:", comp[1])
            print("Maximum absolute error:", comp[2])

            print("\nCONVENTIONAL MAC")
            print("Bias:", base[0])
            print("MSE:", base[1])
            print("Maximum absolute error:", base[2])

            print(
                "\nAccumulator saturated:",
                result["compensated_state"].saturated
            )

    print("\n" + "=" * 70)
    print("SEQUENCE-BASED REFERENCE EVALUATION COMPLETED")
    print("=" * 70)


if __name__ == "__main__":
    main()
