import DefaultTheme from "vitepress/theme";
import "./custom.css";
import LabVerify from "./components/LabVerify.vue";

export default {
  extends: DefaultTheme,
  enhanceApp({ app }) {
    app.component("LabVerify", LabVerify);
  }
};
