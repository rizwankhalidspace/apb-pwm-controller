#ifndef APB_PWM_H
#define APB_PWM_H

#include <stdint.h>

/* Register Offsets */
#define APB_PWM_CTRL_OFFSET       0x00U
#define APB_PWM_PERIOD_OFFSET     0x04U
#define APB_PWM_DEADTIME_OFFSET   0x08U
#define APB_PWM_STATUS_OFFSET     0x0CU
#define APB_PWM_DUTY0_OFFSET      0x10U
#define APB_PWM_DUTY_OFFSET(ch)   (APB_PWM_DUTY0_OFFSET + ((uint32_t)(ch) * 4U))

/* CTRL Register Bit Masks */
#define APB_PWM_CTRL_CH_EN_MASK   0x0FU
#define APB_PWM_CTRL_POL_BIT      (1U << 4)
#define APB_PWM_CTRL_COMP_EN_BIT  (1U << 5)

/* STATUS Register Bit Masks */
#define APB_PWM_STATUS_RUN_MASK   0x0FU
#define APB_PWM_STATUS_FAULT_BIT  (1U << 4)

typedef struct {
    volatile uint32_t CTRL;
    volatile uint32_t PERIOD;
    volatile uint32_t DEADTIME;
    volatile uint32_t STATUS;
    volatile uint32_t DUTY[4];
} apb_pwm_t;

static inline void apb_pwm_init(apb_pwm_t *pwm, uint16_t period, uint8_t deadtime) {
    pwm->CTRL     = 0U;
    pwm->PERIOD   = (uint32_t)period;
    pwm->DEADTIME = (uint32_t)deadtime;
}

static inline void apb_pwm_set_duty(apb_pwm_t *pwm, uint8_t ch, uint16_t duty) {
    if (ch < 4U) {
        pwm->DUTY[ch] = (uint32_t)duty;
    }
}

static inline void apb_pwm_enable(apb_pwm_t *pwm, uint8_t ch_mask, uint8_t comp_en, uint8_t pol) {
    uint32_t ctrl = (uint32_t)(ch_mask & APB_PWM_CTRL_CH_EN_MASK);
    if (pol)     ctrl |= APB_PWM_CTRL_POL_BIT;
    if (comp_en) ctrl |= APB_PWM_CTRL_COMP_EN_BIT;
    pwm->CTRL = ctrl;
}

static inline void apb_pwm_clear_fault(apb_pwm_t *pwm) {
    pwm->STATUS = APB_PWM_STATUS_FAULT_BIT; /* Write-1-to-Clear */
}

#endif /* APB_PWM_H */
