import { expect, test } from '@playwright/test';
import type { app } from '../../src/app/core';

test('a judge can send a part picture to the cloud without a browser model', async ({ page }) => {
  const button = (name: string) => page.getByRole('button', { name, exact: true });
  const answer = { object: 'Camera body', label_text: 'EOS 90D', marks: [] };
  await page.goto('/?fake=1&device=unavailable&answer=' + encodeURIComponent(JSON.stringify(answer)) + '#/setup');
  await page.getByRole('textbox', { name: 'Shop name' }).fill('Pine Camera');
  await button('Start').click();
  // Cloud help is switched on as a judge does it: More, the switch, then the two questions.
  await button('More').click();
  const help = page.getByRole('switch', { name: 'Cloud help', exact: true });
  await help.check();
  await button('Continue').click();
  const questions = page.locator('[data-questions]');
  await questions.getByRole('button', { name: 'Yes', exact: true }).click();
  await questions.locator('#up-country').selectOption('CA');
  await questions.getByRole('button', { name: 'Continue', exact: true }).click();
  await expect(help).toBeChecked();
  await button('Home').click();
  await button('New rental').click();
  await button('Open rental').click();
  await page.waitForFunction(() => {
    // The app may not be up yet: wait for it.
    const state = (window as Window & { __shell?: typeof app }).__shell?.state;
    return state?.freshFetch && state.consent.cloud_help_on && state.gate.kind === 'unavailable';
  });

  const capture = page.locator('[data-screen="S6"]');
  await expect(capture.locator('[data-state="model-missing"]')).toHaveCount(0);
  const [chooser] = await Promise.all([page.waitForEvent('filechooser'), button('Camera').click()]);
  await chooser.setFiles({
    name: 'part.png',
    mimeType: 'image/png',
    buffer: Buffer.from('iVBORw0KGgoAAAANSUhEUgAAACAAAAAYCAIAAAAUMWhjAAAAUUlEQVR4nGN49+YxTRHDqAWD2gJdc2c0NGoBVkNJRVSwoGLlcVpZADQaGVHZAjTTcdkxWC3AajpWOwarD+hhAc1TET3yATGIgAVUR6MWDLwFABeFVnRhL/PeAAAAAElFTkSuQmCC', 'base64'),
  });

  const sheet = page.getByRole('dialog', { name: 'What goes up', exact: true });
  const send = sheet.getByRole('button', { name: 'Send', exact: true });
  await expect(sheet).toBeVisible();
  await expect(send).toBeDisabled();
  await sheet.getByRole('checkbox', { name: 'I checked this image. It has no personal or confidential content.' }).check();
  await send.click();

  await expect(sheet).toBeHidden();
  await expect(capture.getByRole('textbox', { name: 'Words on the label', exact: true })).toHaveValue('EOS 90D');
  await expect(capture.locator('[data-chip="cloud"]')).toHaveText('In the cloud');
});
