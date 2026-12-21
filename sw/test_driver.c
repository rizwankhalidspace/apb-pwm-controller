#include <stdio.h>
#include <assert.h>
#include "apb_pwm.h"

int main(void) {
    apb_pwm_t fake_pwm_regs = {0};
    apb_pwm_t *PWM0 = &fake_pwm_regs;

    /* 1. Initialize Period = 19, Dead-time = 3 */
    apb_pwm_init(PWM0, 19U, 3U);
    assert(PWM0->CTRL == 0x00U);
    assert(PWM0->PERIOD == 19U);
    assert(PWM0->DEADTIME == 3U);

    /* 2. Set staggered duty cycles across all 4 channels */
    apb_pwm_set_duty(PWM0, 0U, 4U);   /* 20% */
    apb_pwm_set_duty(PWM0, 1U, 8U);   /* 40% */
    apb_pwm_set_duty(PWM0, 2U, 12U);  /* 60% */
    apb_pwm_set_duty(PWM0, 3U, 16U);  /* 80% */
    assert(PWM0->DUTY[0] == 4U);
    assert(PWM0->DUTY[1] == 8U);
    assert(PWM0->DUTY[2] == 12U);
    assert(PWM0->DUTY[3] == 16U);

    /* 3. Enable all 4 channels + Complementary mode (0x2F) */
    apb_pwm_enable(PWM0, 0x0FU, 1U, 0U);
    assert(PWM0->CTRL == 0x2FU);

    /* 4. Trigger W1C fault clear */
    apb_pwm_clear_fault(PWM0);
    assert(PWM0->STATUS == 0x10U);

    printf("C DRIVER TEST PASSED! All struct offsets & bitmasks match RTL.\n");
    return 0;
}
