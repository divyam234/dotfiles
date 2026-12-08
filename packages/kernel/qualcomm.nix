# Hardware infrastructure shared by the SM4250 and SM8250 phone kernels.
{ lib }:
with lib.kernel;
{
  SERIAL_QCOM_GENI = yes;
  SOUNDWIRE = yes;
  SOUNDWIRE_QCOM = yes;
  DRM_MSM = yes;
  INPUT_PM8941_PWRKEY = yes;
  INTERCONNECT_QCOM = yes;
  MFD_SPMI_PMIC = yes;
  NVMEM_SPMI_SDAM = yes;
  PHY_QCOM_USB_SNPS_FEMTO_V2 = yes;
  PINCTRL_LPASS_LPI = yes;
  PINCTRL_QCOM_SPMI_PMIC = yes;
  POWER_RESET_QCOM_PON = yes;
  QCOM_AOSS_QMP = yes;
  QCOM_APR = yes;
  QCOM_FASTRPC = yes;
  QCOM_GPI_DMA = yes;
  QCOM_LLCC = yes;
  QCOM_RMTFS_MEM = yes;
  QCOM_SMD_RPM = yes;
  QCOM_SMEM = yes;
  QCOM_SPMI_ADC5 = yes;
  QCOM_SPMI_TEMP_ALARM = yes;
  QCOM_SYSMON = yes;
  QCOM_WDT = yes;
  QRTR = yes;
  QRTR_SMD = yes;
  REGULATOR_QCOM_USB_VBUS = yes;
  REMOTEPROC = yes;
  RPMSG_QCOM_GLINK_SMEM = yes;
  RPMSG_QCOM_SMD = yes;
  SND_SOC_QCOM = yes;
  SPMI = yes;
  TYPEC_QCOM_PMIC = yes;
  USB_DWC3 = yes;
  USB_DWC3_QCOM = yes;
}
